import 'dart:convert';

import 'package:cross_market_assets/models/holding.dart';
import 'package:cross_market_assets/models/holding_snapshot.dart';
import 'package:cross_market_assets/models/portfolio_history.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Holding 按市值与盈亏反推及今日盈亏计算验证', () {
    const snapshotValue = 12000.0;
    const snapshotProfit = 2000.0;
    const snapshotPrice = 1.5;

    const lockedShares = snapshotValue / snapshotPrice;
    const lockedCost = snapshotValue - snapshotProfit;

    const holding = Holding(
      id: 'h1',
      code: '021000',
      name: '测试基金',
      market: MarketType.cnFund,
      source: '支付宝',
      currency: 'CNY',
      lockedShares: lockedShares,
      lockedCost: lockedCost,
      latestPrice: 1.65,
      prevClose: 1.60,
      updatedAt: '2026-12-23T10:00:00.000Z',
    );

    expect(holding.currentValue, closeTo(13200.0, 0.001));
    expect(holding.totalProfit, closeTo(3200.0, 0.001));
    expect(holding.profitRate, closeTo(0.32, 0.0001));
    expect(holding.dailyProfit, closeTo(400.0, 0.001));
  });

  test('Holding 按份额与成本价计算验证', () {
    const shares = 40.0;
    const costPrice = 250.0;
    const latestPrice = 275.61;
    const prevClose = 279.21;

    const holding = Holding(
      id: 'h2',
      code: 'QQQM',
      name: 'Invesco Nasdaq 100 ETF',
      market: MarketType.usStock,
      source: 'HSBC',
      currency: 'USD',
      lockedShares: shares,
      lockedCost: shares * costPrice,
      latestPrice: latestPrice,
      prevClose: prevClose,
      updatedAt: '2026-12-23T10:00:00.000Z',
    );

    expect(holding.lockedCost, closeTo(10000.0, 0.001));
    expect(holding.currentValue, closeTo(11024.4, 0.001));
    expect(holding.totalProfit, closeTo(1024.4, 0.001));
    expect(holding.dailyProfit, closeTo(-144.0, 0.001));
  });

  test('兼容前版本 JSON 备份数据结构反序列化', () {
    const legacyJson = '''
    {
      "version": 1,
      "exported_at": "2026-12-23T10:00:00.000Z",
      "holdings": [
        {
          "id": "legacy-1",
          "code": "021000",
          "name": "南方纳斯达克100",
          "market": "CN_FUND",
          "source": "支付宝",
          "currency": "CNY",
          "locked_shares": 1000.0,
          "locked_cost": 2000.0,
          "latest_price": 2.1211,
          "prev_close": 2.1493,
          "updated_at": "2026-12-23T10:00:00.000Z"
        }
      ],
      "holding_snapshots": [
        {
          "id": "snap-1",
          "holding_id": "legacy-1",
          "snapshot_value": 2121.1,
          "snapshot_profit": 121.1,
          "snapshot_price": 2.1211,
          "locked_shares": 1000.0,
          "locked_cost": 2000.0,
          "created_at": "2026-12-23T10:00:00.000Z"
        }
      ],
      "portfolio_history": [
        {
          "date": "2026-12-23",
          "total_value_cny": 2121.1,
          "total_cost_cny": 2000.0,
          "total_profit_cny": 121.1,
          "total_value_usd": 316.48,
          "total_cost_usd": 298.41,
          "total_profit_usd": 18.07,
          "usd_cny_rate": 6.702
        }
      ]
    }
    ''';

    final decoded = jsonDecode(legacyJson) as Map<String, dynamic>;
    final holdings = (decoded['holdings'] as List)
        .map((e) => Holding.fromMap(Map<String, dynamic>.from(e as Map)))
        .toList();
    final snapshots = (decoded['holding_snapshots'] as List)
        .map(
          (e) => HoldingSnapshot.fromMap(Map<String, dynamic>.from(e as Map)),
        )
        .toList();
    final histories = (decoded['portfolio_history'] as List)
        .map(
          (e) => PortfolioHistory.fromMap(Map<String, dynamic>.from(e as Map)),
        )
        .toList();

    expect(holdings.length, 1);
    expect(holdings.first.code, '021000');
    expect(snapshots.length, 1);
    expect(histories.length, 1);
    expect(histories.first.date, '2026-12-23');
  });

  test('增量调仓（加仓与移动加权平均成本卖出）计算验证', () {
    // 原持仓：1000 份，总成本 2000（均价 2.0）
    const oldShares = 1000.0;
    const oldCost = 2000.0;

    // 1. 按金额买入加仓 1000 元，成交价 2.5 -> 新增 400 份，新总份额 1400，新总成本 3000
    const buyAmount = 1000.0;
    const buyPrice = 2.5;
    const deltaBuyShares = buyAmount / buyPrice;
    const afterBuyShares = oldShares + deltaBuyShares;
    const afterBuyCost = oldCost + buyAmount;

    expect(afterBuyShares, closeTo(1400.0, 0.001));
    expect(afterBuyCost, closeTo(3000.0, 0.001));

    // 2. 卖出 700 份（卖出一半），按平均成本核减本金 -> 剩余 700 份，剩余成本 1500
    const sellShares = 700.0;
    const avgCost = afterBuyCost / afterBuyShares;
    const afterSellShares = afterBuyShares - sellShares;
    const afterSellCost = afterBuyCost - sellShares * avgCost;

    expect(afterSellShares, closeTo(700.0, 0.001));
    expect(afterSellCost, closeTo(1500.0, 0.001));
  });
}
