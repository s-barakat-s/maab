# Adhkar horizon integration

The Adhkar tab uses the approved `maab-adhkar-page` Flutter page, images,
shader and motion. The shell gives it the full screen and slides the bottom
navigation away while the custom editor or Hisn al-Muslim panel is open.
The reader and its modes, details, audio, feedback and Daily Wird recording
remain in `WirdReaderScreen`.

## Existing storage

- Custom collections still use `adhkar.customCollections.v1` and the same IDs.
- Existing collection/item IDs and creation dates survive edits and reordering.
- `CustomDhikrItem.sourceId` is optional, so old stored records still decode.
  New library picks retain their source/Quran metadata through this field.
- Rename/reorder keeps today's progress. Changing texts, repetitions or the
  collection membership resets today's reading progress. Historical records stay.
- Linked Daily Wird tasks are renamed/deleted through the existing repository.
- All existing custom collections remain visible. The approved one-custom-wird
  layout is used; `severalCustoms` remains off.

## Hisn al-Muslim: ready for content

`DuaRepository` is the replaceable data interface. `AssetDuaRepository` currently
loads `assets/data/duas/duas.json`, which deliberately contains empty lists.
No demo religious texts are shown. The UI displays a pending-content message.

The asset schema is:

```json
{
  "sections": [{"name": "SECTION_NAME", "planet": "travel"}],
  "duas": [{
    "id": "STABLE_ID",
    "section": "SECTION_NAME",
    "title": "VERIFIED_TITLE",
    "text": "VERIFIED_TEXT",
    "source": "VERIFIED_REFERENCE",
    "note": null,
    "count": 1,
    "planet": "travel"
  }]
}
```

Supported planet names: `morning`, `evening`, `prayer`, `sleep`, `travel`,
`wake`, `rain`, `relief`. Search, section filters, counters, library picks and
favourites become usable when verified content is provided. Favourite IDs are
stored locally in `adhkar.duas.favourites.v1`, latest last. To use a future
service, inject a `DuaRepository` into `AdhkarCategoriesScreen`; UI changes are
unnecessary. Sharing is an optional callback and remains hidden until connected.

## Validation

Run `flutter analyze` and the tests under `test/features/adhkar_horizon`,
`test/features/adhkar`, and `test/features/adhkar_strand`.
A full rebuild is required for the added fragment shader and font declaration.
Profile-mode visual/performance checks on physical Android devices remain
necessary for GPU rendering and keyboard/scroll behavior.
