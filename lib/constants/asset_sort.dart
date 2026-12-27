// Port of constants/asset-sort.js and constants/favorite-asset-sort.js.
// ignore_for_file: constant_identifier_names

const Map<String, String> ASSET_SORT_MODES = {
  // by the assets' index, which the user sets by dragging
  'CUSTOM': 'custom',
  // by total value (price × count), highest first
  'VALUE': 'value',
};

const String ASSET_SORT_MODE_KEY = 'asset-sort-mode';

/// How the favorite rates are ordered, on the rates page and its widget
const Map<String, String> FAVORITE_SORT_MODES = {
  // by the favorites' own order, which the user sets by dragging
  'CUSTOM': 'custom',
  // the biggest 24h rise first
  'GAIN': 'gain',
  // the biggest 24h fall first
  'LOSS': 'loss',
  // the highest price first
  'PRICE': 'price',
};

const Map<String, String> FAVORITE_SORT_MODE_MAPPER = {
  'custom': 'دستی',
  'gain': 'بیشترین رشد',
  'loss': 'بیشترین افت',
  'price': 'بیشترین قیمت',
};

const String FAVORITE_SORT_MODE_KEY = 'favorite-asset-sort-mode';
