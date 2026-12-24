import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tasbeh/app/audio/application_media_runtime.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/repositories/quran_repository.dart';
import 'tasmee_alignment.dart';

bool get tasmeeDebugEnabled =>
    kDebugMode && defaultTargetPlatform == TargetPlatform.android;

class TasmeeDebugScreen extends StatefulWidget {
  const TasmeeDebugScreen({
    required this.repository,
    required this.start,
    this.end,
    super.key,
  });
  final QuranRepository repository;
  final AyahKey start;
  final AyahKey? end;
  @override
  State<TasmeeDebugScreen> createState() => _TasmeeDebugScreenState();
}

class _TasmeeDebugScreenState extends State<TasmeeDebugScreen>
    with WidgetsBindingObserver {
  static const channel = MethodChannel('maab/debug_tasmee');
  late final TextEditingController start = TextEditingController(
    text: widget.start.serialize(),
  );
  late final TextEditingController end = TextEditingController(
    text: (widget.end ?? widget.start).serialize(),
  );
  String reference = '',
      raw = '',
      status = 'اختر الآيات ثم ابدأ. الحد الأقصى للتسجيل ٦٠ ثانية.';
  List<TasmeeEdit> edits = const [];
  bool busy = false, recording = false;
  String selectedModel = 'whisper';
  int? loadMs;
  int? inferenceMs;
  Timer? limit;

  @override
  void initState() {
    super.initState();
    if (widget.end != null && widget.start.compareTo(widget.end!) > 0) {
      start.text = widget.end!.serialize();
      end.text = widget.start.serialize();
    }
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && recording) {
      limit?.cancel();
      unawaited(channel.invokeMethod<void>('cancel'));
      setState(() {
        recording = false;
        busy = false;
        status = 'أُلغي التسجيل عند مغادرة التطبيق.';
      });
    }
  }

  Future<void> begin() async {
    setState(() {
      busy = true;
      raw = '';
      edits = const [];
      reference = '';
      inferenceMs = null;
      loadMs = null;
    });
    try {
      final first = AyahKey.parse(start.text.trim()),
          last = AyahKey.parse(end.text.trim());
      if (first.compareTo(last) > 0 ||
          !await widget.repository.containsAyah(first) ||
          !await widget.repository.containsAyah(last)) {
        throw const FormatException('حدود الآيات غير صحيحة');
      }
      final ayahs = await widget.repository.getAyahRange(first, last);
      if (ayahs.isEmpty || ayahs.length > 20) {
        throw const FormatException('اختر من آية إلى ٢٠ آية');
      }
      reference = ayahs.map((a) => a.textUthmani).join('\n');
      if (!mounted) return;
      final granted = await channel.invokeMethod<bool>('permission') ?? false;
      if (!granted) {
        throw const FormatException('لم يُمنح إذن الميكروفون');
      }
      if (!mounted ||
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed)
        return;
      await ApplicationMediaRuntime.instance.stopForDebugMicrophoneCapture();
      if (!mounted) return;
      await channel.invokeMethod<void>('start', {'model': selectedModel});
      if (!mounted) {
        await channel.invokeMethod<void>('cancel');
        return;
      }
      setState(() {
        recording = true;
        status = 'جارٍ التسجيل محليًا…';
      });
      limit = Timer(const Duration(seconds: 60), () {
        if (recording) unawaited(finish());
      });
    } catch (e) {
      if (mounted) setState(() => status = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> finish() async {
    limit?.cancel();
    setState(() {
      busy = true;
      recording = false;
      status = 'جارٍ التفريغ على الجهاز…';
    });
    try {
      // No reference text, ayah identity, or prompt crosses this channel.
      final result = await channel.invokeMapMethod<String, dynamic>(
        'stopAndTranscribe',
      );
      if (!mounted) return;
      final recognized = result!['text'] as String;
      setState(() {
        raw = recognized;
        loadMs = result['loadMs'] as int;
        inferenceMs = result['inferenceMs'] as int;
      });
      final comparison = alignTasmeeWords(reference, recognized);
      setState(() {
        edits = comparison;
        status = 'نتيجة تجريبية؛ فروق نصية آلية وليست حكمًا على صحة التلاوة.';
      });
    } catch (e) {
      if (mounted) setState(() => status = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    limit?.cancel();
    unawaited(channel.invokeMethod<void>('cancel').catchError((_) {}));
    start.dispose();
    end.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!tasmeeDebugEnabled) return const SizedBox.shrink();
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('التسميع التجريبي')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'تجريبي — ليس تصحيحًا قرآنيًا معتمدًا. قد يحذف التعرف كلمات أو يختلقها. لا يُقيّم التجويد.',
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: const ValueKey('tasmee-model-selector'),
              initialValue: selectedModel,
              decoration: const InputDecoration(labelText: 'النموذج التجريبي'),
              items: const [
                DropdownMenuItem(value: 'whisper', child: Text('Whisper')),
                DropdownMenuItem(value: 'nvidia', child: Text('NVIDIA')),
              ],
              onChanged: busy || recording
                  ? null
                  : (value) {
                      if (value == null) return;
                      setState(() {
                        selectedModel = value;
                        raw = '';
                        edits = const [];
                        loadMs = null;
                        inferenceMs = null;
                      });
                    },
            ),
            TextField(
              controller: start,
              enabled: !busy && !recording,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(
                labelText: 'بداية: سورة:آية (1:1)',
              ),
            ),
            TextField(
              controller: end,
              enabled: !busy && !recording,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(
                labelText: 'نهاية: سورة:آية (1:7)',
              ),
            ),
            Wrap(
              spacing: 12,
              children: [
                FilledButton(
                  onPressed: busy || recording ? null : begin,
                  child: const Text('بدء التسجيل'),
                ),
                OutlinedButton(
                  onPressed: recording && !busy ? finish : null,
                  child: const Text('إيقاف وتفريغ'),
                ),
              ],
            ),
            if (busy) const LinearProgressIndicator(),
            Text(status),
            if (loadMs != null) Text('تحميل النموذج: $loadMs ms'),
            if (inferenceMs != null) Text('مدة الاستدلال: $inferenceMs ms'),
            const Divider(),
            const Text('النص القرآني المرجعي دون تعديل'),
            SelectableText(reference),
            const Divider(),
            const Text('النص المتعرف عليه — الخام'),
            SelectableText(raw),
            const Divider(),
            const Text('فروق الكلمات بعد تطبيع نسخ المقارنة فقط'),
            for (final edit in edits.where(
              (e) => e.kind != TasmeeEditKind.match,
            ))
              ListTile(
                dense: true,
                title: Text(switch (edit.kind) {
                  TasmeeEditKind.missing => 'مفقودة: ${edit.reference}',
                  TasmeeEditKind.inserted => 'مضافة: ${edit.recognized}',
                  TasmeeEditKind.substituted =>
                    'مستبدلة: ${edit.reference} ← ${edit.recognized}',
                  TasmeeEditKind.match => '',
                }),
              ),
            if (inferenceMs != null &&
                edits.every((e) => e.kind == TasmeeEditKind.match))
              const Text('لا فروق نصية وفق المقارنة؛ هذا لا يثبت صحة التلاوة.'),
          ],
        ),
      ),
    );
  }
}
