// Port of services/resource.service.js. Every call is SILENT (no error toast;
// the app works offline and these run in the background).
import '../libs/http.dart';

Future<dynamic> getResourceList() => http.get('/resources', showErrorNotification: false);

Future<dynamic> createResource(Map<String, dynamic> resource) =>
    http.post('/resources', resource, showErrorNotification: false);

Future<dynamic> insertManyResourceIntoServer(List<Map<String, dynamic>> resources) =>
    http.put('/resources', resources, showErrorNotification: false);

Future<dynamic> editResource(Map<String, dynamic> resource) =>
    http.put('/resources/${resource['id']}', resource, showErrorNotification: false);

Future<dynamic> deleteResource(String resourceId) =>
    http.delete('/resources/$resourceId', showErrorNotification: false);
