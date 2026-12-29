import '../data/models.dart';

/// شركات السبائك المصرية، والكاش باك المعلن للجرام (×1000) فوق سعر بيع الذهب الخام، والسبيكة في غلافها المقفول.
///
/// الأرقام بتاريخ 28 ديسمبر 2026 من https://gramaty.app/prices/bullion، وبتتغير، فالمستخدم يقدر يعدّلها لكل سبيكة.
/// مش بنقرا مواقع الشركات أوتوماتيك: مفيش API معلن ليها، وشروط BTC بتمنع البرامج اللي بتسحب الأسعار.
const bullionDealers = <String, int>{
  'BTC': 28500,
  'Gold Era': 28000,
  'Sam': 24000,
  'Swiss Gold': 26000,
  'El Galla Gold': 29000,
  'El Raei': 15000,
  'Negm Eldin Gold': 55000,
  'MB Gold': 28500,
  'ME Gold': 29000,
  'Diwan Gold': 22000,
  'Ajyal Gold': 26000,
  'Selema Gold': 14000,
  'Master Gold': 24000,
};

/// الكاش باك المعلن للجرام في الجنيهات الذهب (الربع والنصف والجنيه) في غلافها، بتاريخ 29 ديسمبر 2026
/// من https://gramaty.app/prices/gold-pound وصفحات النصف والربع والخمسة. نجم الدين بيختلف حسب العملة.
const _coinCashback = <String, int>{
  'BTC': 24000,
  'Gold Era': 24000,
  'Sam': 20500,
  'Swiss Gold': 23000,
  'El Galla Gold': 25000,
  'El Raei': 15000,
  'MB Gold': 24000,
  'Diwan Gold': 19000,
  'Ajyal Gold': 22500,
  'Selema Gold': 10000,
  'Master Gold': 21000,
};
const _negmEldinCoins = {8000: 30000, 4000: 35000, 2000: 40000};
const _fivePoundDealers = {'BTC', 'El Galla Gold', 'MB Gold', 'Ajyal Gold', 'Selema Gold'};

/// الكاش باك المعلن لعملة وزنها [coinWeight]، أو null لو مش معروف.
int? knownCoinCashback(String dealer, int coinWeight) {
  if (dealer == 'Negm Eldin Gold') return _negmEldinCoins[coinWeight];
  final small = coinWeight == 8000 || coinWeight == 4000 || coinWeight == 2000;
  return small || (coinWeight == 40000 && _fivePoundDealers.contains(dealer)) ? _coinCashback[dealer] : null;
}

const _gram = 1000;

/// الكاش باك المعلن لسبيكة من [dealer]، أو null لو مش معروف فالمستخدم يكتبه.
/// المعلن لكل الشركات للسبايك لحد 100 جم. الأوزان الأكبر معروفة لـ BTC وGold Era بس.
int? knownCashback(String dealer, MetalKey key, int? weight) {
  if (weight == null) return null;
  final small = weight <= 100 * _gram;
  final large = weight >= 250 * _gram && weight <= 1000 * _gram;
  if (key == (metal: 'gold', purity: 24)) {
    if (small) return bullionDealers[dealer];
    if (large && (dealer == 'BTC' || dealer == 'Gold Era')) return 12000;
  }
  if (key == (metal: 'silver', purity: 999) && dealer == 'BTC') {
    if (small) return 2500;
    if (large) return 250;
  }
  return null;
}
