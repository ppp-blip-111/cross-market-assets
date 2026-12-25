import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/holding.dart';
import '../providers/portfolio_provider.dart';
import '../utils/formatters.dart';
import '../widgets/currency_switcher.dart';
import '../widgets/holding_card.dart';
import '../widgets/mini_chart_card.dart';
import '../widgets/summary_card.dart';
import '../widgets/trade_adjust_sheet.dart';
import 'chart_page.dart';
import 'edit_holding_page.dart';
import 'holding_detail_page.dart';

/// 首页：总资产看板 + 曲线入口 + 筛选与持仓列表
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  Future<void> _onRefresh(BuildContext context) async {
    final err = await context.read<PortfolioProvider>().refreshMarketData();
    if (!context.mounted) return;
    if (err != null && err.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('部分行情更新异常:\n$err'),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }

  Future<void> _showRateDialog(BuildContext context) async {
    final provider = context.read<PortfolioProvider>();
    bool manualEnabled = provider.manualRateEnabled;
    final rateCtrl = TextEditingController(
      text: provider.effectiveRate.toStringAsFixed(4),
    );

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('USD/CNY 汇率设置'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '当前实时/缓存汇率: ${provider.liveUsdCnyRate.toStringAsFixed(4)}',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('手动覆盖汇率'),
                value: manualEnabled,
                onChanged: (v) => setState(() => manualEnabled = v),
              ),
              if (manualEnabled)
                TextField(
                  controller: rateCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: '固定汇率 (1 USD = ? CNY)',
                    border: OutlineInputBorder(),
                  ),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () async {
                final val =
                    double.tryParse(rateCtrl.text.trim()) ?? provider.effectiveRate;
                if (manualEnabled && val <= 0) return;
                await provider.updateRateSettings(
                  manualEnabled: manualEnabled,
                  manualValue: val,
                );
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
    rateCtrl.dispose();
  }

  Future<void> _showExportDialog(BuildContext context) async {
    final jsonStr = await context.read<PortfolioProvider>().exportBackupJson();
    if (!context.mounted) return;

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('导出 JSON 备份'),
        content: SizedBox(
          width: double.maxFinite,
          height: 260,
          child: SingleChildScrollView(
            child: SelectableText(
              jsonStr,
              style: const TextStyle(fontSize: 11, fontFamily: 'monospace'),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('关闭'),
          ),
          FilledButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: jsonStr));
              if (ctx.mounted) {
                Navigator.of(ctx).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('已复制全部账本数据到剪贴板'),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            },
            icon: const Icon(Icons.copy_rounded, size: 16),
            label: const Text('复制 JSON'),
          ),
        ],
      ),
    );
  }

  Future<void> _showImportDialog(BuildContext context) async {
    final ctrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('从 JSON 恢复数据'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '注意：导入将覆盖当前的持仓、更新记录与历史曲线数据。',
              style: TextStyle(fontSize: 12, color: AppColors.profit),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: ctrl,
              maxLines: 7,
              style: const TextStyle(fontSize: 11, fontFamily: 'monospace'),
              decoration: const InputDecoration(
                hintText: '在此粘贴导出的 JSON 备份内容...',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () async {
                  final data = await Clipboard.getData(Clipboard.kTextPlain);
                  if (data?.text != null) {
                    ctrl.text = data!.text!;
                  }
                },
                icon: const Icon(Icons.paste_rounded, size: 16),
                label: const Text('从剪贴板粘贴'),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () async {
              final text = ctrl.text.trim();
              if (text.isEmpty) return;
              try {
                await context
                    .read<PortfolioProvider>()
                    .importBackupJson(text);
                if (ctx.mounted) {
                  Navigator.of(ctx).pop();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('数据恢复成功'),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('导入失败: $e'),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                }
              }
            },
            child: const Text('确认恢复'),
          ),
        ],
      ),
    );
    ctrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<PortfolioProvider>();
    final holdings = provider.filteredHoldings;
    final sources = provider.availableSources;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text(
          '跨市场资产',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        backgroundColor: AppColors.background,
        elevation: 0,
        scrolledUnderElevation: 0,
        actions: [
          IconButton(
            tooltip: provider.hideAmounts ? '显示金额' : '隐藏金额',
            icon: Icon(
              provider.hideAmounts
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
              size: 21,
            ),
            onPressed: provider.toggleHideAmounts,
          ),
          Center(
            child: CurrencySwitcher(
              isUsd: provider.displayUsd,
              onToggle: provider.toggleDisplayCurrency,
            ),
          ),
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'rate') {
                _showRateDialog(context);
              } else if (value == 'export') {
                _showExportDialog(context);
              } else if (value == 'import') {
                _showImportDialog(context);
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'rate', child: Text('汇率设置')),
              PopupMenuItem(value: 'export', child: Text('导出 JSON 备份')),
              PopupMenuItem(value: 'import', child: Text('导入 JSON 恢复')),
            ],
          ),
        ],
      ),
      body: provider.isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: () => _onRefresh(context),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 96),
                children: [
                  // 1. 总资产看板
                  SummaryCard(
                    currencySymbol: provider.displaySymbol,
                    totalValue: provider.totalValueDisplay,
                    totalCost: provider.totalCostDisplay,
                    totalProfit: provider.totalProfitDisplay,
                    totalProfitRate: provider.totalProfitRate,
                    dailyProfit: provider.dailyProfitDisplay,
                    usdCnyRate: provider.effectiveRate,
                    isManualRate: provider.manualRateEnabled,
                    hideAmounts: provider.hideAmounts,
                    onToggleHide: provider.toggleHideAmounts,
                    onTapRate: () => _showRateDialog(context),
                  ),
                  const SizedBox(height: 12),

                  // 2. 曲线卡片入口
                  MiniChartCard(
                    history: provider.history,
                    isUsd: provider.displayUsd,
                    hideAmounts: provider.hideAmounts,
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const ChartPage()),
                      );
                    },
                  ),
                  const SizedBox(height: 16),

                  // 3. 市场筛选
                  Row(
                    children: [
                      _FilterChipButton(
                        label: '全部',
                        selected: provider.marketFilter == null,
                        onTap: () => provider.setMarketFilter(null),
                      ),
                      const SizedBox(width: 8),
                      _FilterChipButton(
                        label: '国内基金',
                        selected: provider.marketFilter == MarketType.cnFund,
                        onTap: () =>
                            provider.setMarketFilter(MarketType.cnFund),
                      ),
                      const SizedBox(width: 8),
                      _FilterChipButton(
                        label: '美股/ETF',
                        selected: provider.marketFilter == MarketType.usStock,
                        onTap: () =>
                            provider.setMarketFilter(MarketType.usStock),
                      ),
                    ],
                  ),

                  // 4. 来源 Chip 筛选
                  if (sources.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _SourceChip(
                            label: '全部来源',
                            selected: provider.sourceFilter == null,
                            onTap: () => provider.setSourceFilter(null),
                          ),
                          ...sources.map(
                            (src) => Padding(
                              padding: const EdgeInsets.only(left: 8),
                              child: _SourceChip(
                                label: src,
                                selected: provider.sourceFilter == src,
                                onTap: () => provider.setSourceFilter(src),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),

                  // 5. 持仓列表或空状态
                  if (holdings.isEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        vertical: 40,
                        horizontal: 24,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.card,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: AppColors.border.withValues(alpha: 0.7),
                        ),
                      ),
                      child: Column(
                        children: [
                          const Icon(
                            Icons.account_balance_wallet_outlined,
                            size: 40,
                            color: AppColors.textSecondary,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            provider.holdings.isEmpty
                                ? '还没有记录任何持仓'
                                : '当前筛选条件下没有持仓',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            '点击右下角「+」录入国内基金或美股持仓，支持下拉刷新实时行情。',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    ...holdings.map(
                      (h) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: HoldingCard(
                          holding: h,
                          hideAmounts: provider.isHoldingHidden(h.id),
                          onToggleHide: provider.hideAmounts
                              ? provider.toggleHideAmounts
                              : () => provider.toggleHoldingHidden(h.id),
                          onAdjust: () => showTradeAdjustSheet(context, h),
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) =>
                                    HoldingDetailPage(holdingId: h.id),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                ],
              ),
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const EditHoldingPage()),
          );
        },
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('记一笔'),
      ),
    );
  }
}

class _FilterChipButton extends StatelessWidget {
  const _FilterChipButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label, style: const TextStyle(fontSize: 13)),
      selected: selected,
      onSelected: (_) => onTap(),
    );
  }
}

class _SourceChip extends StatelessWidget {
  const _SourceChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return FilterChip(
      label: Text(label, style: const TextStyle(fontSize: 12)),
      selected: selected,
      onSelected: (_) => onTap(),
      visualDensity: VisualDensity.compact,
    );
  }
}
