// Which route shows which ported view. Each migration phase adds its screens here;
// routes without an entry show ComingSoonView with the route title.
import '../../components/general/premium_gift_modal.dart';
import '../../components/view_component/tools/profile/reset_data_otp.dart';
import '../../components/general/premium_purchase_bottom_sheet.dart';
import '../../views/add_transaction/add_transaction_view.dart';
import '../../views/tools/account/account.dart';
import '../../views/tools/account/change_password.dart';
import '../../views/tools/account/edit_profile.dart';
import '../../views/tools/passcode/passcode.dart';
import '../../views/tools/passcode/set_passcode.dart';
import '../../views/tools/passcode/verify_passcode.dart';
import '../../views/tools/premium/premium.dart';
import '../../views/auth/forget_password/forget_password_view.dart';
import '../../views/budget/budget_detail.dart';
import '../../views/budget/budget_view.dart';
import '../../views/dashboard/dashboard_settings_view.dart';
import '../../views/dashboard/dashboard_view.dart';
import '../../views/dashboard/widget_settings/quick_access_settings.dart';
import '../../views/auth/forget_password/reset_password_view.dart';
import '../../views/auth/login_view.dart';
import '../../views/auth/signup/otp_confirm_view.dart';
import '../../views/auth/signup/signup_view.dart';
import '../../views/due/due_view.dart';
import '../../views/intro/intro_view.dart';
import '../../views/lock_view.dart';
import '../../views/payment/payment_result_view.dart';
import '../../views/tools/category/category_list.dart';
import '../../views/tools/assets/assets.dart';
import '../../views/tools/assets/single_asset.dart';
import '../../views/tools/check/check.dart';
import '../../views/tools/check/check_detail.dart';
import '../../views/tools/currency/currency.dart';
import '../../views/tools/contacts/contacts.dart';
import '../../views/tools/debt/debt.dart';
import '../../views/tools/debt/single_debt.dart';
import '../../views/tools/goals/goal_details.dart';
import '../../views/tools/goals/goals.dart';
import '../../views/tools/import_tx/import_tx.dart';
import '../../views/tools/loan/loan.dart';
import '../../views/tools/backup/local/local.dart';
import '../../views/tools/backup/sync/sync.dart';
import '../../views/tools/loan/loan_detail.dart';
import '../../views/tools/notes/notes.dart';
import '../../views/transactions/category_view.dart';
import '../../views/transactions/transactions_view.dart';
import '../../views/tools/tx_messages/tx_messages_view.dart';
import '../../views/tx_messages_list/tx_messages_list_view.dart';
import '../../views/tools/palette/palette.dart';
import '../../views/tools/resources/credit_wallet_detail.dart';
import '../../views/tools/resources/resource_detail.dart';
import '../../views/tools/resources/resources.dart';
import '../../views/tools/reminders/reminders.dart';
import '../../views/tools/settings/settings.dart';
import '../../views/tools/support/support.dart';
import '../../views/tools/tools_view.dart';
import 'route_names.dart';
import 'routes.dart';

void registerViews() {
  sheetBuilders.addAll({
    RouteNames.premiumPurchase: premiumPurchaseSheetPage,
    RouteNames.setPasscode: setPasscodeSheetPage,
    RouteNames.premiumGift: premiumGiftSheetPage,
    RouteNames.signupPremium: signupPremiumSheetPage,
    RouteNames.resetDataOtp: resetDataOtpSheetPage,
    RouteNames.verifyPasscode: verifyPasscodeSheetPage,
    RouteNames.addTransaction: addTransactionSheetPage,
  });

  viewBuilders.addAll({
    RouteNames.intro: (state) => const IntroView(),
    RouteNames.dashboard: (state) => const DashboardView(),
    RouteNames.dashboardSettings: (state) => const DashboardSettingsView(),
    RouteNames.transactions: transactionsViewFor,
    RouteNames.transactionsCategory: categoryViewFor,
    RouteNames.budget: (state) => const BudgetView(),
    RouteNames.budgetDetail: (state) => BudgetDetailView(budgetId: state.pathParameters['id'] ?? ''),
    RouteNames.quickAccessSettings: (state) => const QuickAccessSettings(),
    RouteNames.resourceDetail: (state) => ResourceDetailView(resourceId: state.pathParameters['id'] ?? ''),
    RouteNames.creditWalletDetail: (state) => CreditWalletDetailView(walletId: state.pathParameters['id'] ?? ''),
    RouteNames.importTx: (state) => const ImportTxView(),
    RouteNames.palette: (state) => const PaletteView(),
    RouteNames.settings: (state) => const SettingsView(),
    RouteNames.reminders: (state) => const RemindersView(),
    RouteNames.resources: (state) => const ResourcesView(),
    RouteNames.categories: (state) => const CategoryListView(),
    RouteNames.login: (state) => const LoginView(),
    RouteNames.signupView: (state) => const SignupView(),
    RouteNames.signupConfirm: (state) => const OtpConfirmView(),
    RouteNames.forgetPasswordView: (state) => const ForgetPasswordView(),
    RouteNames.resetPassword: (state) => const ResetPasswordView(),
    RouteNames.changePassword: (state) => const ChangePasswordView(),
    RouteNames.lock: (state) => const LockView(),
    RouteNames.tools: (state) => const ToolsView(),
    RouteNames.account: (state) => const AccountView(),
    RouteNames.editProfile: (state) => const EditProfileView(),
    RouteNames.premium: (state) => const PremiumView(),
    RouteNames.goals: (state) => const GoalsView(),
    RouteNames.goalDetails: (state) => GoalDetailsView(goalId: state.pathParameters['id'] ?? ''),
    RouteNames.passcode: (state) => const PasscodeView(),
    RouteNames.loan: (state) => LoanView(displayType: state.uri.queryParameters['displayType']),
    RouteNames.loanDetail: (state) => LoanDetailView(loanId: state.pathParameters['id'] ?? ''),
    RouteNames.notes: (state) => const NotesView(),
    RouteNames.check: (state) => const CheckView(),
    RouteNames.checkDetail: (state) => CheckDetailView(checkId: state.pathParameters['id'] ?? ''),
    RouteNames.assets: (state) => const AssetsView(),
    RouteNames.assetDetail: (state) => SingleAssetView(assetKey: state.pathParameters['key'] ?? ''),
    RouteNames.currency: (state) => const CurrencyView(),
    RouteNames.txMessagesList: (state) => const TxMessagesListView(),
    RouteNames.txMessages: (state) => const TxMessagesView(),
    RouteNames.sync: (state) => const SyncView(),
    RouteNames.local: (state) => const LocalBackupView(),
    RouteNames.support: (state) => const SupportView(),
    RouteNames.due: (state) => const DueView(),
    RouteNames.contacts: (state) => const ContactsView(),
    RouteNames.debt: (state) => const DebtView(),
    RouteNames.debtContact: (state) => SingleDebtView(contactId: state.pathParameters['id'] ?? ''),
    RouteNames.paymentSuccess: (state) => const PaymentResultView(success: true),
    RouteNames.paymentFailed: (state) => const PaymentResultView(success: false),
  });
}
