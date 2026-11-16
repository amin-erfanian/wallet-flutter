// Port of services/application.service.js
import '../libs/http.dart';

Future<dynamic> getAppInfo() => http.get('/app-info', showErrorNotification: false); // SILENT

Future<dynamic> getUpdatedCurrencies({bool showErrorNotification = true}) =>
    http.get('/currencies', showErrorNotification: showErrorNotification);
