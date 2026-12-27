// Port of services/assets.service.js. SILENT: no error toast; the app works
// offline and these run in the background. Only the rates can show one, when
// the user asked for them.
import '../libs/http.dart';

Future<dynamic> getAssetsValue({bool showErrorNotification = true}) =>
    http.get('/assets/value', showErrorNotification: showErrorNotification);

Future<dynamic> getServerAssets() => http.get('/assets', showErrorNotification: false);

Future<dynamic> insertManyAssetsIntoServer(List<Map<String, dynamic>> assets) =>
    http.put('/assets', assets, showErrorNotification: false);

Future<dynamic> getServerCustomAssetsValue() => http.get('/assets/custom-value', showErrorNotification: false);

Future<dynamic> insertManyCustomAssetsIntoServer(List<Map<String, dynamic>> customAssets) =>
    http.put('/assets/custom-value', customAssets, showErrorNotification: false);

Future<dynamic> getServerAssetTransactions() => http.get('/asset-transactions', showErrorNotification: false);

Future<dynamic> insertManyAssetTransactionsIntoServer(List<Map<String, dynamic>> transactions) =>
    http.put('/asset-transactions', transactions, showErrorNotification: false);
