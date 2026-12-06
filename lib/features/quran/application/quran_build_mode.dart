/// Enables the complete, provenance-preserving Quran research bundle only for
/// an explicitly requested private QA release. This does not mark any bundled
/// resource as production-approved and must remain false for public releases.
const bool isPrivateQuranQaBuild = bool.fromEnvironment(
  'MAAB_PRIVATE_QURAN_QA',
);
