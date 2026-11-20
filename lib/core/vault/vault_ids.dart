final RegExp _safeId = RegExp(r'^[A-Za-z0-9-]{1,64}$');

/// Ids become file names, so only letters, digits and dashes (1 to 64) pass.
/// The message never contains the id.
void checkSafeId(String id) {
  if (!_safeId.hasMatch(id)) throw ArgumentError('Invalid id');
}

/// True for file names that are valid ids (so not `.tmp` leftovers).
bool isStoredName(String name) => _safeId.hasMatch(name);
