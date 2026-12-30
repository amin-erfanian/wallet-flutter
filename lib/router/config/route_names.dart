// Route names, identical to router/config/routes.js (plus the custom pages and
// bottom sheets that became routes in the Flutter app).
class RouteNames {
  // auth layout
  static const login = 'login';
  static const signupView = 'signup-view';
  static const signupConfirm = 'signup-confirm';
  static const forgetPasswordView = 'forget-password-view';
  static const resetPassword = 'reset-password';

  // main layout
  static const dashboard = 'dashboard';
  static const dashboardSettings = 'dashboard-settings';
  static const quickAccessSettings = 'quick-access-settings';
  static const transactions = 'transactions';
  static const transactionsCategory = 'transactions-category';
  static const txMessagesList = 'tx-messages-list';
  static const budget = 'budget';
  static const budgetDetail = 'budget-detail';
  static const due = 'due';
  static const tools = 'tools';
  static const account = 'account';
  static const editProfile = 'edit-profile';
  static const changePassword = 'change-password';
  static const premium = 'premium';
  static const txMessages = 'tx-messages';
  static const categories = 'categories';
  static const settings = 'settings';
  static const reminders = 'reminders';
  static const sync = 'sync';
  static const local = 'local';
  static const cloud = 'cloud';
  static const palette = 'palette';
  static const resources = 'resources';
  static const resourceDetail = 'resource-detail';
  static const creditWalletDetail = 'credit-wallet-detail';
  static const notes = 'notes';
  static const goals = 'goals';
  static const goalDetails = 'goal-details';
  static const loan = 'loan';
  static const loanDetail = 'loan-detail';
  static const importTx = 'import-tx';
  static const support = 'support';
  static const assets = 'assets';
  static const assetDetail = 'asset-detail';
  static const currency = 'currency';
  static const contacts = 'contacts';
  static const debt = 'debt';
  static const debtContact = 'debt-contact';
  static const guides = 'guides';
  static const passcode = 'passcode';
  static const check = 'check';
  static const checkDetail = 'check-detail';

  // no layout
  static const lock = 'lock';
  static const intro = 'intro';
  static const paymentSuccess = 'payment-success';
  static const paymentFailed = 'payment-failed';

  // custom pages (were in-page <transition> blocks)
  static const notifications = 'notifications';
  static const widgetSettings = 'widget-settings';
  static const titledTransactions = 'titled-transactions';

  // bottom sheets
  static const addTransaction = 'add-transaction';
  static const premiumPurchase = 'premium-purchase';
  static const setPasscode = 'set-passcode';
  static const premiumGift = 'premium-gift';
  static const signupPremium = 'signup-premium';
  static const resetDataOtp = 'reset-data-otp';
  static const verifyPasscode = 'verify-passcode';
}
