// Part of modules/contact-redirects (the rest comes with contacts, Phase 10).

/// A contact merged into another one: deleted, pointing at its replacement.
bool isReplacedContact(Map<String, dynamic>? contact) =>
    contact?['isDeleted'] == true &&
    contact?['replacedBy'] != null &&
    contact?['replacedBy'] != '';
