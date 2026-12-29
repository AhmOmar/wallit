import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/money.dart';
import '../data/models.dart';

/// العيارات المتاحة لكل معدن. الذهب بالعيار، والفضة بالنقاء من 1000.
const metalPurities = <String, List<int>>{
  'gold': [24, 22, 21, 18, 14],
  'silver': [999, 925, 800],
};

/// سعر بيع الجرام (اللي التاجر بيدفعه لك، من غير مصنعية) بالجنيه المصري.
///
/// - الذهب: سعر السوق المصري من Gramaty، مجاني ومن غير مفتاح برخصة CC BY 4.0، ولازم نذكر المصدر
///   (https://github.com/gramatyapp/egypt-gold-price-api).
/// - الفضة: مفيش مصدر مصري مفتوح ليها، فبنقدّرها من السعر العالمي وسعر الدولار من xaus.com (https://xaus.com/api).
///   ده تقدير، والتاجر ممكن يدفع أقل أو أكتر.
class MetalPriceService {
  MetalPriceService({this._client});
  final http.Client? _client;

  static const currency = 'EGP';
  static final goldUrl = Uri.parse('https://api.gramaty.app/v1/latest.json');
  static final silverUrl = Uri.parse('https://xaus.com/api/v1/spot?currency=EGP&compact=1');
  static const _gramsPerOunce = 31.1034768;

  /// أسعار كل عيارات [metal]، أو قايمة فاضية لو مفيش نت أو الرد مش مفهوم.
  Future<List<MetalQuote>> fetch(String metal) async {
    final client = _client ?? http.Client();
    try {
      final res = await client.get(metal == 'gold' ? goldUrl : silverUrl).timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) return const [];
      final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      return metal == 'gold' ? parseGold(json) : parseSilver(json);
    } catch (_) {
      return const [];
    } finally {
      if (_client == null) client.close();
    }
  }

  static List<MetalQuote> parseGold(Map<String, dynamic> json) {
    if (json['currency'] != currency || json['unit'] != 'gram') throw const FormatException('unexpected unit');
    final asOf = DateTime.parse(json['checked_at'] as String);
    final prices = json['prices'] as Map<String, dynamic>;
    return [
      for (final k in metalPurities['gold']!)
        if (prices['$k'] case {'sell': final num sell} when sell > 0)
          MetalQuote((metal: 'gold', purity: k), Money.toMinor(sell.toDouble()), asOf),
    ];
  }

  static List<MetalQuote> parseSilver(Map<String, dynamic> json) {
    if ((json['xau'] as Map<String, dynamic>)['currency'] != currency) throw const FormatException('unexpected currency');
    final ounceUsd = (json['silver_usd_oz'] as num).toDouble();
    final rate = (json['fx_rate'] as num).toDouble();
    if (ounceUsd <= 0 || rate <= 0) throw const FormatException('bad price');
    final asOf = DateTime.parse((json['price_as_of'] ?? json['updated_at']) as String);
    return [
      for (final p in metalPurities['silver']!)
        MetalQuote((metal: 'silver', purity: p), Money.toMinor(ounceUsd * rate / _gramsPerOunce * p / 1000), asOf),
    ];
  }
}
