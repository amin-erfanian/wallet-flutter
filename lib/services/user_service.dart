// Port of services/user.service.js (same endpoints).
import '../libs/http.dart';

Future<dynamic> signup(Map<String, dynamic> userData) => http.post('/auth/signup', userData);
Future<dynamic> phoneVerification(Map<String, dynamic> userData) => http.post('/auth/verify-phone', userData);
Future<dynamic> forgetPassword(String phone) => http.post('/auth/forget-password', {'phone': phone});
Future<dynamic> resetPassword(Map<String, dynamic> userData) => http.post('/auth/reset-password', userData);
Future<dynamic> login(Map<String, dynamic> userData) => http.post('/auth/login', userData);
Future<dynamic> updateProfile(Map<String, dynamic> profileData) =>
    http.put('/profile', profileData, showErrorNotification: false); // SILENT
Future<dynamic> changePassword(Map<String, dynamic> userData) => http.post('/profile/change-password', userData);
Future<dynamic> deleteUserServerData() => http.delete('/profile/delete-user-data');
Future<dynamic> confirmDeleteUserServerData(Map<String, dynamic> data) =>
    http.post('/profile/confirm-delete-user-data', data);
Future<dynamic> sendTicket(Map<String, dynamic> ticketData) => http.post('/ticket', ticketData);
