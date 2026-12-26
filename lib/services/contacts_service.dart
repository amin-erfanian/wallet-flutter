// Port of services/contacts.service.js (SILENT calls).
import '../libs/http.dart';

Future<dynamic> getContacts() => http.get('/contacts', showErrorNotification: false);

Future<dynamic> insertManyContactsIntoServer(List<Map<String, dynamic>> contacts) =>
    http.put('/contacts', contacts, showErrorNotification: false);
