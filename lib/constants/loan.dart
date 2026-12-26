// GENERATED from client/src/constants/loan.js by js2dart.mjs. Data identical to the Vue app.
// ignore_for_file: constant_identifier_names

const PAYMENT_PERIODS = [
  {'name': 'روز', 'value': 'day'},
  {'name': 'هفته', 'value': 'week'},
  {'name': 'ماه', 'value': 'month'},
  {'name': 'سال', 'value': 'year'},
];

const DEFAULT_PAYMENT_PERIOD = {'name': 'ماه', 'value': 'month'};

const LOAN_DIRECTIONS = ['payable'];

const DEFAULT_LOAN_DIRECTION = 'payable';

const LOAN_SORT_MODES = {
  'NEAREST_DUE': 'nearest-due',
  'REMAINING_DESC': 'remaining-desc',
  'REMAINING_ASC': 'remaining-asc',
  'CLOSEST_TO_DONE': 'closest-to-done',
  'CREATED': 'created',
  'MANUAL': 'manual',
};

const LOAN_SORT_MODE_MAPPER = {
  'nearest-due': 'نزدیک‌ترین قسط',
  'remaining-desc': 'بیشترین مانده',
  'remaining-asc': 'کمترین مانده',
  'closest-to-done': 'نزدیک‌ترین به تسویه',
  'created': 'تاریخ ثبت',
  'manual': 'دستی',
};

const LOAN_SORT_MODE_KEY = 'loan-sort-mode';
