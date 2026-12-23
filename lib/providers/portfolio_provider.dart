import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../db/app_database.dart';
import '../models/holding.dart';
import '../models/holding_snapshot.dart';
import '../models/portfolio_history.dart';
import '../services/market_service.dart';
import '../utils/formatters.dart';

/// 全局资产组合状态管理
class PortfolioProvider extends ChangeNotifier {
  PortfolioProvider({
    AppDatabase? db,
    MarketService? marketService,
  })  : _db = db ?? AppDatabase.instance,
        _marketService = marketService ?? MarketService();

  static const _prefLastRateKey = 'last_usd_cny_rate';
  static const _prefManualRateEnabledKey = 'manual_rate_enabled';
  static const _prefManualRateValueKey = 'manual_rate_value';
  static const _prefDisplayUsdKey = 'display_currency_usd';
  static const double _fallbackRate = 7.20;

  final AppDatabase _db;
  final MarketService _marketService;
  final Uuid _uuid = const Uuid();

  List<Holding> _holdings = [];
  List<PortfolioHistory> _history = [];
  bool _isLoading = false;
  bool _isRefreshing = false;
  bool _displayUsd = false;

  double _usdCnyRate = _fallbackRate;
  bool _manualRateEnabled = false;
  double _manualRate = _fallbackRate;

  MarketType? _marketFilter; // null 表示全部
  String? _sourceFilter; // null 表示全部来源
  String? _lastError;

  List<Holding> get holdings => _holdings;
  List<PortfolioHistory> get history => _history;
  bool get isLoading => _isLoading;
  bool get isRefreshing => _isRefreshing;
  bool get displayUsd => _displayUsd;
  String get displaySymbol => _displayUsd ? '\$' : '¥';
  String get displayCurrency => _displayUsd ? 'USD' : 'CNY';

  double get effectiveRate => _manualRateEnabled ? _manualRate : _usdCnyRate;
  double get liveUsdCnyRate => _usdCnyRate;
  bool get manualRateEnabled => _manualRateEnabled;
  double get manualRate => _manualRate;

  MarketType? get marketFilter => _marketFilter;
  String? get sourceFilter => _sourceFilter;
  String? get lastError => _lastError;

  /// 当前所有持仓中去重后的来源标签列表
  List<String> get availableSources {
    final set = <String>{};
    for (final h in _holdings) {
      if (h.source.trim().isNotEmpty) {
        set.add(h.source.trim());
      }
    }
    final list = set.toList()..sort();
    return list;
  }

  /// 过滤后的持仓列表
  List<Holding> get filteredHoldings {
    return _holdings.where((h) {
      if (_marketFilter != null && h.market != _marketFilter) {
        return false;
      }
      if (_sourceFilter != null && h.source != _sourceFilter) {
        return false;
      }
      return true;
    }).toList();
  }

  // ==================== 全盘汇总指标 ====================

  double _convertToDisplay(double amount, String fromCurrency) {
    final rate = effectiveRate <= 0 ? _fallbackRate : effectiveRate;
    if (_displayUsd) {
      return fromCurrency == 'USD' ? amount : amount / rate;
    } else {
      return fromCurrency == 'CNY' ? amount : amount * rate;
    }
  }

  double get totalValueDisplay => _holdings.fold(
        0.0,
        (sum, h) => sum + _convertToDisplay(h.currentValue, h.currency),
      );

  double get totalCostDisplay => _holdings.fold(
        0.0,
        (sum, h) => sum + _convertToDisplay(h.lockedCost, h.currency),
      );

  double get totalProfitDisplay => totalValueDisplay - totalCostDisplay;

  double get totalProfitRate =>
      totalCostDisplay == 0 ? 0.0 : totalProfitDisplay / totalCostDisplay;

  double get dailyProfitDisplay => _holdings.fold(
        0.0,
        (sum, h) => sum + _convertToDisplay(h.dailyProfit, h.currency),
      );

  // ==================== 初始化与筛选 ====================

  Future<void> initialize() async {
    _isLoading = true;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      _usdCnyRate = prefs.getDouble(_prefLastRateKey) ?? _fallbackRate;
      _manualRateEnabled = prefs.getBool(_prefManualRateEnabledKey) ?? false;
      _manualRate = prefs.getDouble(_prefManualRateValueKey) ?? _usdCnyRate;
      _displayUsd = prefs.getBool(_prefDisplayUsdKey) ?? false;

      await reloadFromDb();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> reloadFromDb() async {
    _holdings = await _db.getAllHoldings();
    _history = await _db.getAllPortfolioHistory();
    // 若当前选中的来源已不存在，重置来源筛选
    if (_sourceFilter != null && !availableSources.contains(_sourceFilter)) {
      _sourceFilter = null;
    }
    notifyListeners();
  }

  Future<void> toggleDisplayCurrency() async {
    _displayUsd = !_displayUsd;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefDisplayUsdKey, _displayUsd);
  }

  void setMarketFilter(MarketType? market) {
    _marketFilter = market;
    notifyListeners();
  }

  void setSourceFilter(String? source) {
    _sourceFilter = source;
    notifyListeners();
  }

  /// 更新手动汇率设置
  Future<void> updateRateSettings({
    required bool manualEnabled,
    required double manualValue,
  }) async {
    _manualRateEnabled = manualEnabled;
    if (manualValue > 0) {
      _manualRate = manualValue;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefManualRateEnabledKey, _manualRateEnabled);
    await prefs.setDouble(_prefManualRateValueKey, _manualRate);

    if (_holdings.isNotEmpty) {
      await _recordTodayPortfolioHistory();
      _history = await _db.getAllPortfolioHistory();
    }
    notifyListeners();
  }

  // ==================== 行情刷新与快照写入 ====================

  /// 下拉刷新：更新汇率和所有标的价格，并写入今日全盘快照
  Future<String?> refreshMarketData() async {
    if (_isRefreshing) return null;
    _isRefreshing = true;
    _lastError = null;
    notifyListeners();

    final errors = <String>[];

    try {
      // 1. 抓取汇率（即使失败也保留上次缓存或手动汇率）
      if (!_manualRateEnabled) {
        try {
          final rate = await _marketService.fetchUsdCnyRate();
          _usdCnyRate = rate;
          final prefs = await SharedPreferences.getInstance();
          await prefs.setDouble(_prefLastRateKey, rate);
        } catch (e) {
          errors.add('汇率更新失败，已沿用 ${effectiveRate.toStringAsFixed(4)}');
        }
      }

      // 2. 并发刷新所有持仓价格
      if (_holdings.isNotEmpty) {
        final nowIso = DateTime.now().toIso8601String();
        await Future.wait(_holdings.map((holding) async {
          try {
            final quote =
                await _marketService.fetchQuote(holding.market, holding.code);
            await _db.updateHoldingPrice(
              id: holding.id,
              latestPrice: quote.latestPrice,
              prevClose: quote.prevClose,
              updatedAt: nowIso,
              name: quote.name.isNotEmpty ? quote.name : holding.name,
            );
          } catch (e) {
            errors.add('${holding.name}(${holding.code}): $e');
          }
        }));
      }

      _holdings = await _db.getAllHoldings();

      // 3. 记录今日全盘快照
      if (_holdings.isNotEmpty) {
        await _recordTodayPortfolioHistory();
      }
      _history = await _db.getAllPortfolioHistory();

      if (errors.isNotEmpty) {
        _lastError = errors.join('\n');
      }
      return _lastError;
    } finally {
      _isRefreshing = false;
      notifyListeners();
    }
  }

  /// 查询单只标的行情（供新增/更新持仓时自动获取价格）
  Future<MarketQuote> fetchSingleQuote(MarketType market, String code) {
    return _marketService.fetchQuote(market, code);
  }

  // ==================== 持仓录入 / 资产更新 / 删除 ====================

  /// 支付宝式“快照反推”保存持仓并记录单标的快照 + 当日全盘快照
  Future<void> saveHoldingBySnapshot({
    String? existingId,
    required MarketType market,
    required String code,
    required String name,
    required String source,
    required double snapshotValue,
    required double snapshotProfit,
    double? snapshotPrice,
  }) async {
    final resolved = await _resolveQuoteIfNeeded(
      existingId: existingId,
      market: market,
      code: code,
      name: name,
      price: snapshotPrice,
    );

    // 核心反推公式
    final lockedShares = snapshotValue / resolved.price;
    final lockedCost = snapshotValue - snapshotProfit;

    await _persistHoldingAndSnapshot(
      existingId: existingId,
      market: market,
      code: resolved.code,
      name: resolved.name,
      source: source,
      lockedShares: lockedShares,
      lockedCost: lockedCost,
      latestPrice: resolved.price,
      prevClose: resolved.prevClose,
      snapshotValue: snapshotValue,
      snapshotProfit: snapshotProfit,
    );
  }

  /// 按“持有份额 + 成本单价”保存持仓并记录单标的快照 + 当日全盘快照
  Future<void> saveHoldingBySharesAndCost({
    String? existingId,
    required MarketType market,
    required String code,
    required String name,
    required String source,
    required double shares,
    required double costPrice,
    double? currentPrice,
  }) async {
    final resolved = await _resolveQuoteIfNeeded(
      existingId: existingId,
      market: market,
      code: code,
      name: name,
      price: currentPrice,
    );

    final lockedShares = shares;
    final lockedCost = shares * costPrice;
    final snapshotValue = shares * resolved.price;
    final snapshotProfit = snapshotValue - lockedCost;

    await _persistHoldingAndSnapshot(
      existingId: existingId,
      market: market,
      code: resolved.code,
      name: resolved.name,
      source: source,
      lockedShares: lockedShares,
      lockedCost: lockedCost,
      latestPrice: resolved.price,
      prevClose: resolved.prevClose,
      snapshotValue: snapshotValue,
      snapshotProfit: snapshotProfit,
    );
  }

  Future<({String code, String name, double price, double prevClose})>
      _resolveQuoteIfNeeded({
    String? existingId,
    required MarketType market,
    required String code,
    required String name,
    double? price,
  }) async {
    final trimmedCode =
        market == MarketType.usStock ? code.trim().toUpperCase() : code.trim();
    var resolvedName = name.trim();
    var resolvedPrice = price ?? 0.0;
    var prevClose = 0.0;

    if (resolvedPrice <= 0 || resolvedName.isEmpty) {
      final quote = await _marketService.fetchQuote(market, trimmedCode);
      if (resolvedPrice <= 0) {
        resolvedPrice = quote.latestPrice;
      }
      prevClose = quote.prevClose;
      if (resolvedName.isEmpty) {
        resolvedName = quote.name;
      }
    }

    if (resolvedPrice <= 0) {
      throw const MarketException('标的价格必须大于 0');
    }

    if (existingId != null && prevClose == 0.0) {
      final existing = _holdings.where((e) => e.id == existingId).firstOrNull;
      if (existing != null) {
        prevClose = existing.prevClose;
      }
    }

    return (
      code: trimmedCode,
      name: resolvedName.isEmpty ? trimmedCode : resolvedName,
      price: resolvedPrice,
      prevClose: prevClose,
    );
  }

  Future<void> _persistHoldingAndSnapshot({
    String? existingId,
    required MarketType market,
    required String code,
    required String name,
    required String source,
    required double lockedShares,
    required double lockedCost,
    required double latestPrice,
    required double prevClose,
    required double snapshotValue,
    required double snapshotProfit,
  }) async {
    final nowIso = DateTime.now().toIso8601String();
    final holdingId = existingId ?? _uuid.v4();

    final holding = Holding(
      id: holdingId,
      code: code,
      name: name,
      market: market,
      source: source.trim(),
      currency: market.currency,
      lockedShares: lockedShares,
      lockedCost: lockedCost,
      latestPrice: latestPrice,
      prevClose: prevClose,
      updatedAt: nowIso,
    );

    final snapshot = HoldingSnapshot(
      id: _uuid.v4(),
      holdingId: holdingId,
      snapshotValue: snapshotValue,
      snapshotProfit: snapshotProfit,
      snapshotPrice: latestPrice,
      lockedShares: lockedShares,
      lockedCost: lockedCost,
      createdAt: nowIso,
    );

    await _db.saveHoldingWithSnapshot(holding, snapshot);
    _holdings = await _db.getAllHoldings();
    await _recordTodayPortfolioHistory();
    _history = await _db.getAllPortfolioHistory();
    notifyListeners();
  }

  /// 删除持仓并刷新当日全盘快照
  Future<void> deleteHolding(String holdingId) async {
    await _db.deleteHolding(holdingId);
    _holdings = await _db.getAllHoldings();
    if (_holdings.isNotEmpty) {
      await _recordTodayPortfolioHistory();
    }
    _history = await _db.getAllPortfolioHistory();
    notifyListeners();
  }

  Future<List<HoldingSnapshot>> getSnapshots(String holdingId) {
    return _db.getSnapshotsByHoldingId(holdingId);
  }

  Future<void> deleteSnapshot(String snapshotId) {
    return _db.deleteSnapshot(snapshotId);
  }

  // ==================== 历史曲线快照 ====================

  Future<void> _recordTodayPortfolioHistory() async {
    final rate = effectiveRate <= 0 ? _fallbackRate : effectiveRate;

    double valueCny = 0.0;
    double costCny = 0.0;
    for (final h in _holdings) {
      if (h.currency == 'USD') {
        valueCny += h.currentValue * rate;
        costCny += h.lockedCost * rate;
      } else {
        valueCny += h.currentValue;
        costCny += h.lockedCost;
      }
    }

    final profitCny = valueCny - costCny;
    final valueUsd = valueCny / rate;
    final costUsd = costCny / rate;
    final profitUsd = profitCny / rate;

    final record = PortfolioHistory(
      date: AppFormatters.todayDateKey(),
      totalValueCny: valueCny,
      totalCostCny: costCny,
      totalProfitCny: profitCny,
      totalValueUsd: valueUsd,
      totalCostUsd: costUsd,
      totalProfitUsd: profitUsd,
      usdCnyRate: rate,
    );

    await _db.upsertPortfolioHistory(record);
  }

  /// 手动补录或编辑指定日期的曲线快照
  Future<void> upsertManualHistory({
    required String date,
    required double totalValueCny,
    required double totalCostCny,
    required double usdCnyRate,
  }) async {
    final rate = usdCnyRate <= 0 ? effectiveRate : usdCnyRate;
    final profitCny = totalValueCny - totalCostCny;
    final record = PortfolioHistory(
      date: date,
      totalValueCny: totalValueCny,
      totalCostCny: totalCostCny,
      totalProfitCny: profitCny,
      totalValueUsd: totalValueCny / rate,
      totalCostUsd: totalCostCny / rate,
      totalProfitUsd: profitCny / rate,
      usdCnyRate: rate,
    );
    await _db.upsertPortfolioHistory(record);
    _history = await _db.getAllPortfolioHistory();
    notifyListeners();
  }

  Future<void> deleteHistoryPoint(String date) async {
    await _db.deletePortfolioHistory(date);
    _history = await _db.getAllPortfolioHistory();
    notifyListeners();
  }

  // ==================== 备份导出 / 导入 ====================

  Future<String> exportBackupJson() {
    return _db.exportAllToJson();
  }

  Future<void> importBackupJson(String jsonStr) async {
    await _db.importAllFromJson(jsonStr);
    await reloadFromDb();
  }
}
