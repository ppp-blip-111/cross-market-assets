/// 全盘每日/每次总资产快照模型，对应 SQLite 表 `portfolio_history`
class PortfolioHistory {
  final String date; // YYYY-MM-DD
  final double totalValueCny;
  final double totalCostCny;
  final double totalProfitCny;
  final double totalValueUsd;
  final double totalCostUsd;
  final double totalProfitUsd;
  final double usdCnyRate;

  const PortfolioHistory({
    required this.date,
    required this.totalValueCny,
    required this.totalCostCny,
    required this.totalProfitCny,
    required this.totalValueUsd,
    required this.totalCostUsd,
    required this.totalProfitUsd,
    required this.usdCnyRate,
  });

  double totalValue(bool isUsd) => isUsd ? totalValueUsd : totalValueCny;

  double totalCost(bool isUsd) => isUsd ? totalCostUsd : totalCostCny;

  double totalProfit(bool isUsd) => isUsd ? totalProfitUsd : totalProfitCny;

  double profitRate(bool isUsd) {
    final cost = totalCost(isUsd);
    if (cost == 0) return 0.0;
    return totalProfit(isUsd) / cost;
  }

  Map<String, dynamic> toMap() {
    return {
      'date': date,
      'total_value_cny': totalValueCny,
      'total_cost_cny': totalCostCny,
      'total_profit_cny': totalProfitCny,
      'total_value_usd': totalValueUsd,
      'total_cost_usd': totalCostUsd,
      'total_profit_usd': totalProfitUsd,
      'usd_cny_rate': usdCnyRate,
    };
  }

  factory PortfolioHistory.fromMap(Map<String, dynamic> map) {
    return PortfolioHistory(
      date: map['date'] as String,
      totalValueCny: (map['total_value_cny'] as num).toDouble(),
      totalCostCny: (map['total_cost_cny'] as num).toDouble(),
      totalProfitCny: (map['total_profit_cny'] as num).toDouble(),
      totalValueUsd: (map['total_value_usd'] as num).toDouble(),
      totalCostUsd: (map['total_cost_usd'] as num).toDouble(),
      totalProfitUsd: (map['total_profit_usd'] as num).toDouble(),
      usdCnyRate: (map['usd_cny_rate'] as num).toDouble(),
    );
  }
}
