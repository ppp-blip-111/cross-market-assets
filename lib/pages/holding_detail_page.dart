import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/holding.dart';
import '../models/holding_snapshot.dart';
import '../providers/portfolio_provider.dart';
import '../utils/formatters.dart';
import '../widgets/trade_adjust_sheet.dart';
import 'edit_holding_page.dart';

/// 单标的明细与历史更新记录页
class HoldingDetailPage extends StatefulWidget {
  const HoldingDetailPage({
    super.key,
    required this.holdingId,
  });

  final String holdingId;

  @override
  State<HoldingDetailPage> createState() => _HoldingDetailPageState();
}

class _HoldingDetailPageState extends State<HoldingDetailPage> {
  List<HoldingSnapshot> _snapshots = [];
  bool _loadingSnapshots = true;

  @override
  void initState() {
    super.initState();
    _loadSnapshots();
  }

  Future<void> _loadSnapshots() async {
    setState(() => _loadingSnapshots = true);
    try {
      final list = await context
          .read<PortfolioProvider>()
          .getSnapshots(widget.holdingId);
      if (mounted) {
        setState(() => _snapshots = list);
      }
    } finally {
      if (mounted) setState(() => _loadingSnapshots = false);
    }
  }

  int _calcBookkeepingDays(Holding holding) {
    DateTime? earliest;
    for (final s in _snapshots) {
      final dt = DateTime.tryParse(s.createdAt);
      if (dt != null && (earliest == null || dt.isBefore(earliest))) {
        earliest = dt;
      }
    }
    earliest ??= DateTime.tryParse(holding.updatedAt);
    if (earliest == null) return 1;
    final diff = DateTime.now().difference(earliest).inDays;
    return diff < 1 ? 1 : diff + 1;
  }

  Future<void> _confirmDeleteHolding(Holding holding) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除持仓'),
        content: Text('确定删除「${holding.name} (${holding.source})」及其所有记账记录吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.profit),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      await context.read<PortfolioProvider>().deleteHolding(holding.id);
      if (mounted) Navigator.of(context).pop();
    }
  }

  Future<void> _openUpdatePage(Holding holding) async {
    final updated = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => EditHoldingPage(existingHolding: holding),
      ),
    );
    if (updated == true) {
      await _loadSnapshots();
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<PortfolioProvider>();
    final holding =
        provider.holdings.where((h) => h.id == widget.holdingId).firstOrNull;

    if (holding == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('持仓详情')),
        body: const Center(child: Text('该持仓已被删除')),
      );
    }

    final symbol = holding.currencySymbol;
    final profitColor = AppColors.byValue(holding.totalProfit);
    final dailyColor = AppColors.byValue(holding.dailyProfit);
    final days = _calcBookkeepingDays(holding);
    final isHidden = provider.isHoldingHidden(holding.id);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(holding.name),
        backgroundColor: AppColors.background,
        elevation: 0,
        scrolledUnderElevation: 0,
        actions: [
          IconButton(
            tooltip: isHidden ? '显示金额' : '隐藏金额',
            icon: Icon(
              isHidden
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
              size: 21,
            ),
            onPressed: provider.hideAmounts
                ? provider.toggleHideAmounts
                : () => provider.toggleHoldingHidden(holding.id),
          ),
          IconButton(
            tooltip: '删除持仓',
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: () => _confirmDeleteHolding(holding),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                // 核心指标卡
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: AppColors.border.withValues(alpha: 0.7),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            '${holding.code} · ${holding.market.label}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              holding.source,
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.primary,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          const Spacer(),
                          Text(
                            '已记账 $days 天',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        isHidden
                            ? '$symbol ****'
                            : AppFormatters.money(
                                holding.currentValue,
                                symbol: symbol,
                              ),
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        isHidden
                            ? '累计盈亏 **** (${AppFormatters.percent(holding.profitRate)})'
                            : '累计盈亏 ${AppFormatters.money(holding.totalProfit, symbol: symbol, signed: true)} (${AppFormatters.percent(holding.profitRate)})',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: profitColor,
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Divider(height: 1, color: AppColors.border),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: _DetailCell(
                              label: '锁定份额',
                              value: isHidden
                                  ? '****'
                                  : AppFormatters.shares(holding.lockedShares),
                            ),
                          ),
                          Expanded(
                            child: _DetailCell(
                              label: '锁定成本 (${holding.currency})',
                              value: isHidden
                                  ? '****'
                                  : AppFormatters.money(
                                      holding.lockedCost,
                                      symbol: symbol,
                                    ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: _DetailCell(
                              label: '最新价格',
                              value: AppFormatters.price(
                                holding.latestPrice,
                                symbol: symbol,
                              ),
                            ),
                          ),
                          Expanded(
                            child: _DetailCell(
                              label: '今日盈亏',
                              value: isHidden
                                  ? '****'
                                  : AppFormatters.money(
                                      holding.dailyProfit,
                                      symbol: symbol,
                                      signed: true,
                                    ),
                              valueColor: dailyColor,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),
                const Text(
                  '历史更新记录（左滑可删除单条）',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 10),

                if (_loadingSnapshots)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_snapshots.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: Text(
                        '暂无快照更新记录',
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  )
                else
                  ..._snapshots.map((snap) {
                    final snapColor = AppColors.byValue(snap.snapshotProfit);
                    return Dismissible(
                      key: ValueKey(snap.id),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 20),
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          color: AppColors.profit,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.delete_outline_rounded,
                          color: Colors.white,
                        ),
                      ),
                      onDismissed: (_) async {
                        await provider.deleteSnapshot(snap.id);
                        setState(() {
                          _snapshots.removeWhere((e) => e.id == snap.id);
                        });
                      },
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.card,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AppColors.border.withValues(alpha: 0.7),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    AppFormatters.fullDateTime(snap.createdAt),
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '锚定价 ${AppFormatters.price(snap.snapshotPrice, symbol: symbol)} · 份额 ${AppFormatters.shares(snap.lockedShares)}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  isHidden
                                      ? '$symbol ****'
                                      : AppFormatters.money(
                                          snap.snapshotValue,
                                          symbol: symbol,
                                        ),
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  isHidden
                                      ? '**** (${AppFormatters.percent(snap.profitRate)})'
                                      : '${AppFormatters.money(snap.snapshotProfit, symbol: symbol, signed: true)} (${AppFormatters.percent(snap.profitRate)})',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w500,
                                    color: snapColor,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
              ],
            ),
          ),

          // 底部固定双按钮：加仓/卖出 + 资产更新
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 50,
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final changed =
                              await showTradeAdjustSheet(context, holding);
                          if (changed == true) {
                            await _loadSnapshots();
                          }
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.primary,
                          side: const BorderSide(color: AppColors.primary),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: const Icon(Icons.swap_vert_rounded),
                        label: const Text(
                          '加仓/卖出',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: SizedBox(
                      height: 50,
                      child: FilledButton.icon(
                        onPressed: () => _openUpdatePage(holding),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: const Icon(Icons.edit_note_rounded),
                        label: const Text(
                          '资产更新',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailCell extends StatelessWidget {
  const _DetailCell({
    required this.label,
    required this.value,
    this.valueColor = AppColors.textPrimary,
  });

  final String label;
  final String value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: valueColor,
          ),
        ),
      ],
    );
  }
}
