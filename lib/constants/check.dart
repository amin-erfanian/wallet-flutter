// Port of constants/check.js. A status's or a type's badge colours are
// `palette.checkBadge('<key>-bg' / '<key>-fg')`; the text colour is also the
// status's bullet.
// ignore_for_file: constant_identifier_names

const CHECK_STATUSES = [
  'in_progress',
  'deposited',
  'collected',
  'entrusted',
  'returned',
  'bounced',
];

const CHECK_STATUS_MAPPER = {
  'in_progress': 'در جریان',
  'deposited': 'خوابیده در بانک',
  'collected': 'وصول شده',
  'entrusted': 'امانت شده',
  'returned': 'استرداد شده',
  'bounced': 'برگشت خورده',
};

/// The checks page's order, from the ⋮ menu
const CHECK_SORT_MODES = {
  // soonest due date first
  'NEAREST': 'nearest',
  'FARTHEST': 'farthest',
  'HIGHEST_AMOUNT': 'highest-amount',
  'LOWEST_AMOUNT': 'lowest-amount',
  // newest added first
  'CREATED': 'created',
  // by the checks' index, which the user sets by dragging
  'MANUAL': 'manual',
};

const CHECK_SORT_MODE_MAPPER = {
  'nearest': 'نزدیک ترین',
  'farthest': 'دورترین',
  'highest-amount': 'بیشترین مبلغ',
  'lowest-amount': 'کمترین مبلغ',
  'created': 'تاریخ ثبت',
  'manual': 'دستی',
};

const CHECK_SORT_MODE_KEY = 'check-sort-mode';

/// A check in one of these has a related transaction: the money moved
const CHECK_TRANSACTION_STATUSES = ['deposited', 'collected'];

/// Under each status in the status sheet
const CHECK_STATUS_HINTS = {
  'in_progress': 'در انتظار سررسید',
  'deposited': 'چک به حساب خوابانده شده',
  'collected': 'مبلغ به حساب واریز شده',
  'entrusted': 'چک به‌عنوان امانت یا ضمانت سپرده شده',
  'returned': 'چک بدون وصول به صادرکننده برگردانده شده',
  'bounced': 'چک برگشت خورده و نیاز به پیگیری دارد',
};
