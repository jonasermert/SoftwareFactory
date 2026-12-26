final _repository = RegExp(
  r'^[a-zA-Z0-9][a-zA-Z0-9_-]{0,38}/[a-zA-Z0-9][a-zA-Z0-9._-]*$',
);

/// OWNER/NAME on GitHub. Which repositories a user may reach is decided by
/// their GitHub access, not by a fixed owner.
bool validRepository(String value) => _repository.hasMatch(value);
