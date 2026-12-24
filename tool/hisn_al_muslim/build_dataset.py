#!/usr/bin/env python3
"""H1: lossless offline DOCX research extraction; never infer religious text.

Run from any directory:
    python tool/hisn_al_muslim/build_dataset.py
    python tool/hisn_al_muslim/build_dataset.py --inspect

The default is strictly offline. --download is the only network-enabled path
and accepts only the official attachment identified on the specified page.
Exit 0 means technical pass, 2 means quarantined/blocked, 1 means execution
failure. A blocked book.json is research evidence, not a canonical release.
No external packages, application files, or Git configuration are modified.
"""

from __future__ import annotations

import argparse
import collections
import gzip
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET
import zipfile


PAGE_URL = "https://islamhouse.com/ar/books/2522"
ATTACHMENT_URL = (
    "https://d1.islamhouse.com/data/ar/ih_books/single_01/ar_Hisn_Almuslim.docx"
)
SOURCE_SHA256 = "7509ed8d485bd6f6af1b2edb12f4066f4d12d1959bcafc04697cd319c6ff3e8a"
EXPECTED = {"chapters": 132, "entries": 267, "footnotes": 314}
ROOT = Path(__file__).resolve().parents[2]
RESEARCH = ROOT / ".hisn_research"
NS = {"w": "http://schemas.openxmlformats.org/wordprocessingml/2006/main"}
MC = "http://schemas.openxmlformats.org/markup-compatibility/2006"
PREFIX = re.compile(r"^([0-9]+)(?=\s|-)")
ENTRY_PREFIX = re.compile(r"^([0-9]+)-")


def w(name):
    return "{" + NS["w"] + "}" + name


def sha(data):
    return hashlib.sha256(data).hexdigest()


def compact(value):
    return json.dumps(value, ensure_ascii=False, separators=(",", ":")).encode("utf-8")


def attrs(element):
    # Keep qualified names so attributes never collide across namespaces.
    return dict(element.attrib)


class IntegrityError(Exception):
    """Only structural descriptions, never source text, enter this message."""


def require(condition, description):
    if not condition:
        raise IntegrityError(description)


def child_value(element, path, default=None):
    child = element.find(path, NS)
    return default if child is None else child.get(w("val"), default)


def own_nodes(paragraph):
    """Each node belongs to its nearest paragraph, including nested textboxes.

    Both AlternateContent representations are retained, explicitly labelled;
    neither is selected or silently deduplicated.
    """
    def visit(node):
        if node is not paragraph and node.tag == w("p"):
            return
        yield node
        for child in node:
            yield from visit(child)
    return visit(paragraph)


def parse_blocks(root, prefix):
    paragraphs = list(root.iter(w("p")))
    parents = {child: parent for parent in root.iter() for child in parent}
    identities = {p: f"{prefix}.{index + 1:04d}" for index, p in enumerate(paragraphs)}
    blocks = []
    event_names = {
        w("tab"): "tab", w("br"): "break",
        w("lastRenderedPageBreak"): "renderedPageBreak",
        w("sym"): "fontSymbol", w("footnoteReference"): "footnoteReference",
        w("endnoteReference"): "endnoteReference",
        w("footnoteRef"): "footnoteMarker", w("endnoteRef"): "endnoteMarker",
        w("instrText"): "fieldInstruction", w("fldChar"): "fieldBoundary",
        w("noBreakHyphen"): "noBreakHyphen", w("softHyphen"): "softHyphen",
    }
    for index, paragraph in enumerate(paragraphs):
        text = []
        events = []
        offset = 0
        for node in own_nodes(paragraph):
            if node.tag == w("t"):
                value = node.text or ""
                text.append(value)
                offset += len(value)
            elif node.tag in event_names:
                event = {"offset": offset, "type": event_names[node.tag]}
                if node.attrib:
                    event["attributes"] = attrs(node)
                if node.text:
                    event["text"] = node.text
                events.append(event)
        block = {"id": identities[paragraph], "sourceParagraphIndex": index,
                 "text": "".join(text)}
        style = child_value(paragraph, "w:pPr/w:pStyle")
        if style is not None:
            block["sourceStyleId"] = style
        numbering = paragraph.find("w:pPr/w:numPr", NS)
        if numbering is not None:
            block["sourceNumbering"] = {
                "numId": child_value(numbering, "w:numId"),
                "level": child_value(numbering, "w:ilvl"),
            }
        if events:
            block["events"] = events
        ancestor = parents.get(paragraph)
        variants = []
        while ancestor is not None:
            if ancestor.tag == w("p") and "parentParagraphId" not in block:
                block["parentParagraphId"] = identities[ancestor]
            if ancestor.tag in {"{" + MC + "}Choice", "{" + MC + "}Fallback"}:
                variants.append({"branch": ancestor.tag.split("}")[-1],
                                 "attributes": attrs(ancestor)})
            ancestor = parents.get(ancestor)
        if variants:
            block["alternateContent"] = variants
        blocks.append(block)
    return blocks


def all_events(blocks, kind):
    return [(block, event) for block in blocks for event in block.get("events", [])
            if event["type"] == kind]


def structural_inventory(parts):
    document = parts["word/document.xml"]
    styles = parts["word/styles.xml"]
    numbering = parts["word/numbering.xml"]
    style_map = {}
    for style in styles.findall("w:style", NS):
        style_map[style.get(w("styleId"))] = {
            "name": child_value(style, "w:name"),
            "basedOn": child_value(style, "w:basedOn"),
            "outlineLevel": child_value(style, "w:pPr/w:outlineLvl"),
            "numId": child_value(style, "w:pPr/w:numPr/w:numId"),
        }
    def inherited_number(style_id, visited=()):
        require(style_id not in visited, "Cyclic paragraph-style inheritance")
        style = style_map.get(style_id, {})
        if style.get("numId") is not None:
            return style["numId"]
        if style.get("basedOn"):
            return inherited_number(style["basedOn"], (*visited, style_id))
        return None
    effective = collections.Counter()
    for paragraph in document.iter(w("p")):
        num_id = child_value(paragraph, "w:pPr/w:numPr/w:numId")
        if num_id is None:
            num_id = inherited_number(child_value(paragraph, "w:pPr/w:pStyle"))
        effective[str(num_id)] += 1
    abstract = []
    for definition in numbering.findall("w:abstractNum", NS):
        abstract.append({
            "id": definition.get(w("abstractNumId")),
            "levels": [{"level": level.get(w("ilvl")),
                        "start": child_value(level, "w:start"),
                        "format": child_value(level, "w:numFmt"),
                        "label": child_value(level, "w:lvlText")}
                       for level in definition.findall("w:lvl", NS)],
        })
    note_rules = []
    for part, root in parts.items():
        if part not in {"word/document.xml", "word/settings.xml"}:
            continue
        for element in root.iter():
            if element.tag in {w("footnotePr"), w("endnotePr")}:
                note_rules.append({"part": part, "type": element.tag.split("}")[-1],
                    "properties": [{"type": child.tag.split("}")[-1],
                                    "attributes": attrs(child)} for child in element]})
    return {"paragraphStyleCounts": dict(collections.Counter(
                child_value(p, "w:pPr/w:pStyle", "(default)")
                for p in document.iter(w("p")))),
            "styles": style_map, "effectiveParagraphNumbering": dict(effective),
            "numberingDefinitions": abstract,
            "numberingInstances": [{"id": n.get(w("numId")),
                "abstractId": child_value(n, "w:abstractNumId")}
                for n in numbering.findall("w:num", NS)],
            "noteNumberingRules": note_rules,
            "tables": len(list(document.iter(w("tbl")))),
            "endnoteReferences": len(list(document.iter(w("endnoteReference"))))}


def partition_document(blocks, inventory):
    """Use explicit source numbering, never expected counts or semantic guesses.

    Only the numbered source paragraph is asserted to be the entry. Unlabelled
    paragraphs remain separate chapter material with an adjacency relationship;
    they are not silently appended to a supplication or discarded.
    """
    heading_styles = {key for key, style in inventory["styles"].items()
                      if style["outlineLevel"] == "0" or key == "222"}
    toc_styles = {key for key, style in inventory["styles"].items()
                  if (style["name"] or "").startswith("toc ")}
    chapter_candidates = [(i, PREFIX.match(b["text"])) for i, b in enumerate(blocks)
                          if b.get("sourceStyleId") in heading_styles
                          and PREFIX.match(b["text"])]
    require(bool(chapter_candidates), "No explicit numbered chapter headings")
    first_chapter = chapter_candidates[0][0]
    numbered_indices = {index for index, _ in chapter_candidates}
    last_heading = chapter_candidates[-1][0]
    # First source heading after the final numbered chapter ends chapter content.
    end = next((i for i in range(last_heading + 1, len(blocks))
                if blocks[i].get("sourceStyleId") in heading_styles), len(blocks))
    require(not any(b.get("sourceStyleId") in toc_styles for b in blocks[first_chapter:end]),
            "TOC unexpectedly overlaps numbered chapter content")
    chapters, entries = [], []
    current = None
    preceding = None
    for index in range(first_chapter, end):
        block = blocks[index]
        if index in numbered_indices:
            match = PREFIX.match(block["text"])
            number = int(match[1])
            current = {"id": f"hisn.chapter.{number:03d}",
                       "originalNumber": number, "originalNumberText": match[1],
                       "headingBlockId": block["id"], "content": []}
            chapters.append(current)
            preceding = None
        else:
            require(current is not None, "Content before first numbered chapter")
            match = ENTRY_PREFIX.match(block["text"])
            if match:
                number = int(match[1])
                entry = {"id": f"hisn.entry.{number:03d}",
                         "originalNumber": number, "originalNumberText": match[1],
                         "chapterId": current["id"], "blockId": block["id"]}
                require(bool(block["text"][match.end():].strip()),
                        f"Empty entry body at source paragraph {index}")
                entries.append(entry)
                current["content"].append({"entryId": entry["id"]})
                preceding = entry["id"]
            else:
                require(not PREFIX.match(block["text"]),
                        f"Unrecognized numeric prefix at source paragraph {index}")
                material = {"blockId": block["id"], "relationship": "sourceAdjacencyOnly"}
                if preceding:
                    material["followsEntryId"] = preceding
                current["content"].append(material)
    toc = [b["id"] for b in blocks if b.get("sourceStyleId") in toc_styles]
    return chapters, entries, {
        "frontMatterBlockIds": [b["id"] for b in blocks[:first_chapter]],
        "backMatterBlockIds": [b["id"] for b in blocks[end:]],
        "tableOfContentsBlockIds": toc,
    }


def extract(source):
    data = source.read_bytes()
    require(sha(data) == SOURCE_SHA256, "Saved source SHA-256 differs from pinned official attachment")
    with zipfile.ZipFile(source) as archive:
        require(archive.testzip() is None, "DOCX ZIP checksum failure")
        names = archive.namelist()
        require(len(names) == len(set(names)), "Duplicate ZIP part names")
        xml_bytes = {name: archive.read(name) for name in sorted(names) if name.endswith(".xml")}
        parts = {name: ET.fromstring(value) for name, value in xml_bytes.items()}
    required = {"word/document.xml", "word/footnotes.xml", "word/endnotes.xml",
                "word/styles.xml", "word/numbering.xml", "word/settings.xml"}
    require(required <= parts.keys(), "Required DOCX XML parts are missing")
    inventory = structural_inventory(parts)  # inspect before classifying content
    require(all(key in {"None", "0"} for key in inventory["effectiveParagraphNumbering"]),
            "Unresolved active automatic paragraph numbering")
    for name, root in parts.items():
        if name.startswith("word/"):
            forbidden = {w("delText"), w("ins"), w("del"), w("altChunk")}
            require(not any(node.tag in forbidden for node in root.iter()),
                    f"Tracked revisions or alternative content import in {name}")
    body = parse_blocks(parts["word/document.xml"], "hisn.block")
    chapters, entries, matter = partition_document(body, inventory)
    refs = all_events(body, "footnoteReference")
    referenced_source_ids = [event["attributes"][w("id")] for _, event in refs]
    require(len(referenced_source_ids) == len(set(referenced_source_ids)),
            "Repeated source footnote IDs require review")
    source_to_id = {source_id: f"hisn.footnote.{ordinal:03d}"
                    for ordinal, source_id in enumerate(referenced_source_ids, 1)}
    notes, infrastructure, note_part_blocks = [], [], []
    for tag, name in [("footnote", "word/footnotes.xml"), ("endnote", "word/endnotes.xml")]:
        for note in parts[name]:
            require(note.tag == w(tag), f"Unexpected note element in {name}")
            source_id = note.get(w("id"))
            kind = note.get(w("type"))
            if kind is not None:
                identity = f"hisn.{tag}.system.{source_id}"
            else:
                require(tag == "footnote", "Unexpected ordinary endnotes require review")
                require(source_id in source_to_id, "Unreferenced ordinary footnote")
                identity = source_to_id[source_id]
            blocks = parse_blocks(note, identity + ".block")
            # Preserve the index in the complete source part, not only the note.
            for offset, block in enumerate(blocks, len(note_part_blocks)):
                block["sourceParagraphIndex"] = offset
            note_part_blocks.extend(blocks)
            record = {"id": identity, "sourcePart": name, "sourceId": source_id,
                      "blocks": blocks}
            if kind:
                record["sourceType"] = kind
                infrastructure.append(record)
            else:
                record.update({"referenceOrdinal": referenced_source_ids.index(source_id) + 1,
                    "originalDisplayedNumber": None,
                    "originalNumbering": "automatic; restart eachPage in source settings",
                    "referringBlockIds": [b["id"] for b, e in refs
                                          if e["attributes"][w("id")] == source_id]})
                require(len(all_events(blocks, "footnoteMarker")) == 1,
                        f"Unexpected marker structure in source footnote {source_id}")
                require(any(b["text"].strip() for b in blocks),
                        f"Empty source footnote {source_id}")
                notes.append(record)
        # Indices in endnotes.xml start again from zero.
        note_part_blocks = []
    require(set(source_to_id) == {n["sourceId"] for n in notes}, "Dangling footnote references")
    for block, event in refs:
        event["footnoteId"] = source_to_id[event["attributes"][w("id")]]
    for entry in entries:
        entry["footnoteIds"] = [e["footnoteId"] for b, e in refs if b["id"] == entry["blockId"]]
    auxiliary = []
    for name, root in parts.items():
        if name.startswith("word/") and name not in {"word/document.xml", "word/footnotes.xml", "word/endnotes.xml"}:
            if list(root.iter(w("p"))):
                require(re.fullmatch(r"word/(header|footer)[0-9]+\.xml", name) is not None,
                        f"Unexpected additional paragraph-bearing part {name}")
                prefix = "hisn." + name.removeprefix("word/").removesuffix(".xml")
                auxiliary.append({"sourcePart": name, "blocks": parse_blocks(root, prefix + ".block")})
    source_info = {"pageUrl": PAGE_URL, "attachmentUrl": ATTACHMENT_URL,
                   "sha256": sha(data), "bytes": len(data),
                   "attribution": "IslamHouse official Arabic attachment; Saeed ibn Ali ibn Wahf Al-Qahtani",
                   "digitalRedistributionRights": "pending"}
    book = {"schemaVersion": 1, "productionApproved": False, "humanReviewStatus": "pending",
            "canonicalReady": False, "source": source_info,
            "extractionPolicy": {
                "text": "Exact w:t codepoints; no normalization, correction or completion",
                "controls": "Separate ordered events at Unicode-codepoint offsets within raw paragraph text",
                "fontSymbols": "Exact font/character attributes; no inferred Unicode substitution",
                "repetitions": "Instructions retained in source blocks; no inferred repetition counts",
                "unlabelledMaterial": "Separate source paragraphs with adjacency, not inferred entry membership",
                "footnoteNumbers": "Opaque OOXML IDs and source reference order; page-local display numbers not inferred",
                "alternateContent": "All branches retained and explicitly labelled, not duplicated within parent text"},
            "chapters": chapters, "entries": entries, "footnotes": notes,
            "blocks": body, **matter, "noteInfrastructure": infrastructure,
            "auxiliaryParts": auxiliary}
    return book, inventory, parts, xml_bytes


def validate(book, inventory, parts):
    checks = {}
    counts = {key: len(book[key]) for key in EXPECTED}
    for key in ["chapters", "entries"]:
        numbers = [record["originalNumber"] for record in book[key]]
        checks[key + "Sequential"] = numbers == list(range(1, len(numbers) + 1))
    checks["footnoteReferenceOrdinalsSequential"] = [n["referenceOrdinal"] for n in book["footnotes"]] == list(range(1, len(book["footnotes"]) + 1))
    checks["sourceFootnoteIdsSequential"] = all(int(b["sourceId"]) == int(a["sourceId"]) + 1
        for a, b in zip(book["footnotes"], book["footnotes"][1:]))
    part_blocks = collections.defaultdict(list)
    part_blocks["word/document.xml"] = book["blocks"]
    for note in [*book["noteInfrastructure"], *book["footnotes"]]:
        part_blocks[note["sourcePart"]].extend(note["blocks"])
    for part in book["auxiliaryParts"]:
        part_blocks[part["sourcePart"]] = part["blocks"]
    comparisons = []
    for name, root in parts.items():
        if not name.startswith("word/") or not list(root.iter(w("p"))):
            continue
        source = "".join(node.text or "" for node in root.iter(w("t")))
        blocks = sorted(part_blocks[name], key=lambda b: b["sourceParagraphIndex"])
        result = "".join(block["text"] for block in blocks)
        require(len(blocks) == len(list(root.iter(w("p")))), f"Paragraph loss in {name}")
        require([b["sourceParagraphIndex"] for b in blocks] == list(range(len(blocks))),
                f"Paragraph order mismatch in {name}")
        require(source == result, f"Exact source-text mismatch in {name}")
        # Independent comparison of every source nontext event and its raw attrs.
        for kind, tag in [("fontSymbol", "sym"), ("footnoteReference", "footnoteReference"),
                          ("footnoteMarker", "footnoteRef"), ("break", "br"),
                          ("tab", "tab"), ("fieldInstruction", "instrText")]:
            source_events = [(attrs(node), node.text or "") for node in root.iter(w(tag))]
            result_events = [(event.get("attributes", {}), event.get("text", ""))
                             for _, event in all_events(blocks, kind)]
            require(source_events == result_events, f"Event preservation mismatch: {name}, {kind}")
        comparisons.append({"part": name, "paragraphs": len(blocks), "characters": len(source),
            "sourceTextSha256": sha(source.encode("utf-8")),
            "extractedTextSha256": sha(result.encode("utf-8")), "exactMatch": True})
    all_blocks = [block for blocks in part_blocks.values() for block in blocks]
    records = [*book["chapters"], *book["entries"], *book["footnotes"],
               *book["noteInfrastructure"], *all_blocks]
    ids = [record["id"] for record in records]
    checks["uniqueIds"] = len(ids) == len(set(ids))
    by_id = {block["id"]: block for block in book["blocks"]}
    chapter_ids = {chapter["id"] for chapter in book["chapters"]}
    entry_ids = {entry["id"] for entry in book["entries"]}
    entry_by_id = {entry["id"]: entry for entry in book["entries"]}
    checks["nonemptyEntries"] = all(by_id[e["blockId"]]["text"].strip() for e in book["entries"])
    checks["entryChapterRelationships"] = all(e["chapterId"] in chapter_ids for e in book["entries"])
    ownership = [*book["frontMatterBlockIds"]]
    for chapter in book["chapters"]:
        ownership.append(chapter["headingBlockId"])
        for item in chapter["content"]:
            if "entryId" in item:
                require(item["entryId"] in entry_by_id, "Chapter points to a missing entry")
                entry = entry_by_id[item["entryId"]]
                require(entry["chapterId"] == chapter["id"], "Entry chapter mismatch")
                ownership.append(entry["blockId"])
            else:
                ownership.append(item["blockId"])
                require(item.get("followsEntryId") is None or item["followsEntryId"] in entry_ids,
                        "Invalid source adjacency relationship")
    ownership.extend(book["backMatterBlockIds"])
    checks["allBodyParagraphsCoveredOnceInSourceOrder"] = ownership == [b["id"] for b in book["blocks"]]
    checks["sourceTextAndOrderingExact"] = all(c["exactMatch"] for c in comparisons)
    checks["noUnicodeReplacementCharacters"] = "\ufffd" not in compact(book).decode("utf-8")
    note_by_id = {note["id"]: note for note in book["footnotes"]}
    checks["validFootnoteRelationships"] = all(
        e.get("footnoteId") in note_by_id
        and note_by_id[e["footnoteId"]]["sourceId"] == e["attributes"][w("id")]
        and block["id"] in note_by_id[e["footnoteId"]]["referringBlockIds"]
        for block, e in all_events(book["blocks"], "footnoteReference"))
    checks["referenceCountsMatch"] = counts == EXPECTED
    symbols = [{"part": name, "blockId": block["id"],
                "offset": event["offset"], "attributes": event["attributes"]}
               for name, blocks in part_blocks.items()
               for block, event in all_events(blocks, "fontSymbol")]
    blockers = []
    # Font-coded glyphs are preserved without guessing; they block canonical text.
    if symbols:
        blockers.append({"code": "UNRESOLVED_FONT_ENCODED_SYMBOLS", "count": len(symbols),
            "description": "Source glyphs lack explicit Unicode text; human-verified glyph mapping is required. No substitution performed.",
            "locations": symbols})
    if any(rule["type"] == "footnotePr" and any(
            p["type"] == "numRestart" and p["attributes"].get(w("val")) == "eachPage"
            for p in rule["properties"]) for rule in inventory["noteNumberingRules"]):
        blockers.append({"code": "PAGE_LOCAL_FOOTNOTE_DISPLAY_NUMBERS",
            "description": "Source restarts footnote display numbering per page. XML contains no fixed displayed numbers. Original rules and IDs are preserved; rendered numbering cannot be asserted by this standard-library extraction."})
    for check, passed in checks.items():
        if not passed:
            blockers.append({"code": "VALIDATION_FAILED", "check": check})
    if counts != EXPECTED:
        blockers.append({"code": "REFERENCE_COUNT_DISCREPANCY", "actual": counts, "expected": EXPECTED})
    return counts, checks, comparisons, blockers


def build(source):
    book, inventory, parts, xml_bytes = extract(source)
    counts, checks, comparisons, blockers = validate(book, inventory, parts)
    raw = compact(book)
    compressed = gzip.compress(raw, compresslevel=9, mtime=0)
    checks["rawDatasetUnder1MiB"] = len(raw) < 1024 * 1024
    if not checks["rawDatasetUnder1MiB"]:
        blockers.append({"code": "DATASET_SIZE_TARGET_EXCEEDED", "bytes": len(raw)})
    manifest = {"schemaVersion": 1, "phase": "H1", "status": "BLOCKED" if blockers else "H1 TECHNICAL PASS",
        "productionApproved": False, "humanReviewStatus": "pending",
        "digitalRedistributionRights": "pending", "source": book["source"],
        "actualCounts": counts, "expectedReferenceCounts": EXPECTED,
        "sizes": {"bookJsonRawBytes": len(raw), "bookJsonGzipBytes": len(compressed)},
        "datasetSha256": sha(raw), "gzipSha256": sha(compressed),
        "validation": checks, "sourceXmlComparison": comparisons,
        "inspection": inventory,
        "xmlPartSha256": {name: sha(value) for name, value in xml_bytes.items()},
        "blockers": blockers,
        "notes": ["Quarantined research output; not approved canonical application content.",
                  "No religious text generated, rewritten, normalized, corrected or completed.",
                  "Unnumbered chapter material is preserved separately; entry membership is not inferred."]}
    return raw, manifest


def download(source):
    if source.exists():
        require(sha(source.read_bytes()) == SOURCE_SHA256, "Existing source differs; refusing overwrite")
        return
    import urllib.request  # Network is not imported or used by offline builds.
    request = urllib.request.Request(ATTACHMENT_URL, headers={"User-Agent": "Mozilla/5.0"})
    with urllib.request.urlopen(request, timeout=60) as response:
        require(response.url == ATTACHMENT_URL, "Unexpected attachment redirect; review required")
        data = response.read()
    require(sha(data) == SOURCE_SHA256, "Downloaded attachment differs; review required")
    source.parent.mkdir(parents=True, exist_ok=True)
    with source.open("xb") as output:
        output.write(data)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--download", action="store_true", help="Fetch only the pinned official DOCX if absent")
    parser.add_argument("--inspect", action="store_true", help="Print structural statistics only")
    parser.add_argument("--output", type=Path, default=RESEARCH / "generated")
    parser.add_argument("--offline-child", action="store_true", help=argparse.SUPPRESS)
    args = parser.parse_args()
    source = RESEARCH / "source" / "hisn_original.docx"
    if args.offline_child:
        require(not args.download, "Offline verifier cannot download")
        import socket
        def deny_network(*_args, **_kwargs):
            raise IntegrityError("Network access attempted during offline verification")
        socket.socket = deny_network
        socket.create_connection = deny_network
    if args.download:
        download(source)
    require(source.is_file(), "Saved DOCX missing; use --download to retrieve the official attachment")
    # Parsing and generation are performed twice from the saved DOCX, not caches.
    raw, manifest = build(source)
    second_raw, second_manifest = build(source)
    require(raw == second_raw and compact(manifest) == compact(second_manifest), "Nondeterministic extraction")
    manifest["validation"]["deterministicOutput"] = True
    if args.inspect:
        print(json.dumps({"actualCounts": manifest["actualCounts"],
            "paragraphStyleCounts": manifest["inspection"]["paragraphStyleCounts"],
            "sourceParagraphs": {c["part"]: c["paragraphs"] for c in manifest["sourceXmlComparison"]},
            "fontEncodedSymbols": sum(b.get("count", 0) for b in manifest["blockers"]
                                      if b["code"] == "UNRESOLVED_FONT_ENCODED_SYMBOLS"),
            "blockerCodes": [b["code"] for b in manifest["blockers"]]}, ensure_ascii=True))
        return 2 if manifest["blockers"] else 0
    # A separate interpreter with sockets disabled must regenerate identical files.
    if not args.offline_child:
        with tempfile.TemporaryDirectory(prefix="offline-check-", dir=RESEARCH) as temporary:
            child = subprocess.run([sys.executable, str(Path(__file__).resolve()),
                "--offline-child", "--output", temporary], capture_output=True, timeout=60)
            require(child.returncode in {0, 2}, "Offline subprocess failed")
            require((Path(temporary) / "book.json").read_bytes() == raw,
                    "Offline regeneration changed book.json")
            # Manifest comparison includes deterministic gzip sizes and source hashes.
            child_manifest = json.loads((Path(temporary) / "manifest.json").read_bytes())
            manifest["validation"]["offlineRegeneration"] = True
            require(compact(child_manifest) == compact(manifest), "Offline regeneration changed manifest.json")
    else:
        manifest["validation"]["offlineRegeneration"] = True
    output = args.output.resolve()
    require(output.is_relative_to(RESEARCH.resolve()), "Output must stay in locally excluded .hisn_research")
    output.mkdir(parents=True, exist_ok=True)
    (output / "book.json").write_bytes(raw)
    (output / "manifest.json").write_bytes(compact(manifest))
    print(json.dumps({"status": manifest["status"], "actualCounts": manifest["actualCounts"],
        "sizes": manifest["sizes"], "sourceSha256": manifest["source"]["sha256"],
        "validation": manifest["validation"],
        "blockerCodes": [b["code"] for b in manifest["blockers"]]}, ensure_ascii=True))
    return 2 if manifest["blockers"] else 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (IntegrityError, OSError, ET.ParseError, zipfile.BadZipFile,
            subprocess.TimeoutExpired) as error:
        # No traceback or XML text: failures print bounded structural descriptions.
        print(json.dumps({"status": "BLOCKED", "error": str(error)[:240]}, ensure_ascii=True))
        raise SystemExit(1)
