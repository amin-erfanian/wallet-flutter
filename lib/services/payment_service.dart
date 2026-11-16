// Port of services/payment.service.js. The provider comes from the build's
// env file (VITE_APP_PROVIDER -> APP_PROVIDER: zarinpal | bazaarpay | myket).
import '../config/env.dart';
import '../libs/http.dart';

Future<dynamic> getSubscriptionPlans() => http.get('/payment/plans');

Future<dynamic> requestPayment(Map<String, dynamic> body) =>
    http.post('/payment/request', {...body, 'provider': Env.appProvider});

Future<dynamic> getPremiumToken() => http.get('/payment/premium-token', showErrorNotification: false); // SILENT
