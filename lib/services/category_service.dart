// Port of services/category.service.js. Every call is SILENT (no error toast;
// the app works offline and these run in the background).
import '../libs/http.dart';

Future<dynamic> getCategories() =>
    http.get('/categories', showErrorNotification: false);

Future<dynamic> addCategory(Map<String, dynamic> category) =>
    http.post('/categories', category, showErrorNotification: false);

Future<dynamic> insertManyCategoriesIntoServer(
        List<Map<String, dynamic>> categories) =>
    http.put('/categories', categories, showErrorNotification: false);

Future<dynamic> editCategory(Map<String, dynamic> category) =>
    http.put('/categories/${category['id']}', category,
        showErrorNotification: false);

Future<dynamic> deleteCategory(String categoryId) =>
    http.delete('/categories/$categoryId', showErrorNotification: false);
