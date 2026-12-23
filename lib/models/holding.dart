/// 市场类型枚举
enum MarketType {
  cnFund('CN_FUND', '国内基金', 'CNY', '¥'),
  usStock('US_STOCK', '美股/ETF', 'USD', '\$');

  const MarketType(this.value, this.label, this.currency, this.symbol);

  final String value;
  final String label;
  final String currency;
  final String symbol;

  static MarketType fromValue(String value) {
    return MarketType.values.firstWhere(
      (e) => e.value == value,
      orElse: () => MarketType.cnFund,
    );
  }
}

/// 持仓标的模型，对应 SQLite 表 `holdings`
class Holding {
  final String id;
  final String code;
  final String name;
  final MarketType market;
  final String source;
  final String currency;
  final double lockedShares;
  final double lockedCost;
  final double latestPrice;
  final double prevClose;
  final String updatedAt;

  const Holding({
    required this.id,
    required this.code,
    required this.name,
    required this.market,
    required this.source,
    required this.currency,
    required this.lockedShares,
    required this.lockedCost,
    required this.latestPrice,
    required this.prevClose,
    required this.updatedAt,
  });

  /// 原币最新市值 = locked_shares * latest_price
  double get currentValue => lockedShares * latestPrice;

  /// 原币累计盈亏 = 原币最新市值 - locked_cost
  double get totalProfit => currentValue - lockedCost;

  /// 原币收益率 = locked_cost == 0 ? 0 : 原币累计盈亏 / locked_cost
  double get profitRate => lockedCost == 0 ? 0.0 : totalProfit / lockedCost;

  /// 今日盈亏（原币） = prev_close > 0 ? locked_shares * (latest_price - prev_close) : 0
  double get dailyProfit =>
      prevClose > 0 ? lockedShares * (latestPrice - prevClose) : 0.0;

  /// 今日涨跌幅
  double get dailyChangeRate =>
      prevClose > 0 ? (latestPrice - prevClose) / prevClose : 0.0;

  /// 原币符号
  String get currencySymbol => currency == 'USD' ? '\$' : '¥';

  Holding copyWith({
    String? id,
    String? code,
    String? name,
    MarketType? market,
    String? source,
    String? currency,
    double? lockedShares,
    double? lockedCost,
    double? latestPrice,
    double? prevClose,
    String? updatedAt,
  }) {
    return Holding(
      id: id ?? this.id,
      code: code ?? this.code,
      name: name ?? this.name,
      market: market ?? this.market,
      source: source ?? this.source,
      currency: currency ?? this.currency,
      lockedShares: lockedShares ?? this.lockedShares,
      lockedCost: lockedCost ?? this.lockedCost,
      latestPrice: latestPrice ?? this.latestPrice,
      prevClose: prevClose ?? this.prevClose,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'code': code,
      'name': name,
      'market': market.value,
      'source': source,
      'currency': currency,
      'locked_shares': lockedShares,
      'locked_cost': lockedCost,
      'latest_price': latestPrice,
      'prev_close': prevClose,
      'updated_at': updatedAt,
    };
  }

  factory Holding.fromMap(Map<String, dynamic> map) {
    return Holding(
      id: map['id'] as String,
      code: map['code'] as String,
      name: map['name'] as String,
      market: MarketType.fromValue(map['market'] as String),
      source: map['source'] as String,
      currency: map['currency'] as String,
      lockedShares: (map['locked_shares'] as num).toDouble(),
      lockedCost: (map['locked_cost'] as num).toDouble(),
      latestPrice: (map['latest_price'] as num).toDouble(),
      prevClose: ((map['prev_close'] as num?) ?? 0).toDouble(),
      updatedAt: map['updated_at'] as String,
    );
  }
}
