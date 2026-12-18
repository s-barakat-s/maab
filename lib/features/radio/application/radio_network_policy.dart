import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Typed state of the current default network, reported by the Android
/// main engine through a narrowly scoped platform channel.
enum RadioNetworkState {
  /// Eligible default Wi-Fi network.
  wifi,

  /// A default network exists but is not Wi-Fi (cellular, VPN, Ethernet,
  /// or otherwise ambiguous); treated conservatively as not permitted.
  other,

  /// No default network.
  unavailable,

  /// State could not be determined (channel missing, engine mismatch, or
  /// platform without support); treated conservatively as not permitted.
  unknown,
}

/// Wi-Fi-only playback policy source.
///
/// The channel is registered only by the main application engine's
/// `MainActivity`; the Tasbeeh overlay engine never imports this feature
/// and therefore never registers it. Native monitoring is registered and
/// unregistered around the periods the policy actually needs it, and
/// events arriving after unregistration are dropped by the native
/// registration guard, so obsolete callbacks cannot overwrite newer
/// default-network state. There are no HTTP probes: this observes the
/// platform's default-network state only.
class RadioNetworkPolicy extends ChangeNotifier {
  RadioNetworkPolicy() {
    _channel.setMethodCallHandler(_handleNativeEvent);
  }

  static const MethodChannel _channel = MethodChannel('tasbeh/radio_network');

  RadioNetworkState _state = RadioNetworkState.unknown;
  bool _monitoring = false;

  /// Latest known state; [RadioNetworkState.unknown] until first check.
  RadioNetworkState get state => _state;

  /// Whether native default-network monitoring is currently registered.
  bool get isMonitoring => _monitoring;

  /// Whether the current default network is an eligible Wi-Fi network.
  /// Unknown, ambiguous, and cellular-only transports are conservatively
  /// not permitted. This is not a guaranteed zero-cellular-byte policy:
  /// network handover can occur before callbacks are delivered.
  bool get isWifiPermitted => _state == RadioNetworkState.wifi;

  /// Reads the live current default-network state from the platform.
  Future<RadioNetworkState> currentState() async {
    try {
      final raw = await _channel.invokeMethod<String>('getNetworkState');
      _state = parse(raw);
    } on Object {
      _state = RadioNetworkState.unknown;
    }
    notifyListeners();
    return _state;
  }

  /// Registers the default-network callback once. Duplicate calls are
  /// ignored, so enable/disable churn cannot double-register natively.
  Future<void> startMonitoring() async {
    if (_monitoring) return;
    try {
      await _channel.invokeMethod<void>('startMonitoring');
      _monitoring = true;
    } on Object {
      _monitoring = false;
    }
    notifyListeners();
  }

  /// Unregisters the default-network callback; late native events are
  /// dropped by the native registration guard.
  Future<void> stopMonitoring() async {
    if (!_monitoring) return;
    _monitoring = false;
    notifyListeners();
    try {
      await _channel.invokeMethod<void>('stopMonitoring');
    } on Object {
      // The engine is gone or the channel is unavailable; nothing to
      // unregister.
    }
  }

  Future<dynamic> _handleNativeEvent(MethodCall call) async {
    if (call.method != 'networkStateChanged') return null;
    _state = parse(call.arguments as String?);
    notifyListeners();
    return null;
  }

  /// Parses the platform's wire representation; anything unrecognized
  /// stays conservatively unknown.
  @visibleForTesting
  static RadioNetworkState parse(String? raw) => switch (raw) {
    'wifi' => RadioNetworkState.wifi,
    'other' => RadioNetworkState.other,
    'unavailable' => RadioNetworkState.unavailable,
    _ => RadioNetworkState.unknown,
  };
}
