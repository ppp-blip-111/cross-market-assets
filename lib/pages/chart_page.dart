import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/portfolio_history.dart';
import '../providers/portfolio_provider.dart';
import '../utils/formatters.dart';
import '../widgets/currency_switcher.dart';
import '../widgets/portfolio_chart.dart';

enum ChartRange { d7, m1, m3, y1, all }

extension ChartRangeX on ChartRange {
  String get label {
    switch (this) {
      case ChartRange.d7:
        return '近7天';
      case ChartRange.m1:
        return '近1月';
      case ChartRange.m3:
        return '近3月';
      case ChartRange.y1:
        return '近1年';
      case ChartRange.all:
        return '全部';
    }
  }

  int? get days {
    switch (this) {
      case ChartRange.d7:
        return 7;
      case ChartRange.m1:
        return 30;
      case ChartRange.m3:
        return 90;
      case ChartRange.y1:
        return 365;
      case ChartRange.all:
        return null;
    }
  }
}

/// 总市值与累计收益曲线分析页
class ChartPage extends StatefulWidget {
  const ChartPage({super.key});

  @override
  State<ChartPage> createState() => _ChartPageState();
}

class _ChartPageState extends State<ChartPage> {
  bool _isProfitMode = false; // false: 总市值曲线, true: 累计收益曲线
  bool _profitAsRate = false; // false: 累计盈亏金额, true: 累计收益率(%)
  ChartRange _range = ChartRange.all;

  List<PortfolioHistory> _filterHistory(List<PortfolioHistory> all) {
    final days = _range.days;
    if (days == null || all.isEmpty) return all;
    final cutoff = DateTime.now().subtract(Duration(days: days));
    final cutoffStr = DateFormat('yyyy-MM-dd').format(cutoff);
    return all.where((e) => e.date.compareTo(cutoffStr) >= 0).toList();
  }

  Future<void> _showUpsertHistoryDialog({PortfolioHistory? initial}) async {
    final provider = context.read<PortfolioProvider>();
    DateTime selectedDate = initial != null
        ? (DateTime.tryParse(initial.date) ?? DateTime.now())
        : DateTime.now();
    final valueCtrl = TextEditingController(
      text: initial != null ? initial.totalValueCny.toStringAsFixed(2) : '',
    );
    final costCtrl = TextEditingController(
      text: initial != null ? initial.totalCostCny.toStringAsFixed(2) : '',
    );
    final rateCtrl = TextEditingController(
      text: (initial?.usdCnyRate ?? provider.effectiveRate).toStringAsFixed(4),
    );

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            final dateStr = DateFormat('yyyy-MM-dd').format(selectedDate);
            return AlertDialog(
              title: Text(initial == null ? '补录历史点位' : '编辑历史点位'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('日期', style: TextStyle(fontSize: 13)),
                      subtitle: Text(
                        dateStr,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      trailing: TextButton(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: selectedDate,
                            firstDate: DateTime(2015),
                            lastDate: DateTime.now(),
                          );
                          if (picked != null) {
                            setDialogState(() => selectedDate = picked);
                          }
                        },
                        child: const Text('选择日期'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: valueCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: '当日总市值 (CNY ¥)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: costCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: '当日总成本 (CNY ¥)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: rateCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: '当日 USD/CNY 汇率',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('取消'),
                ),
                FilledButton(
                  onPressed: () async {
                    final v = double.tryParse(valueCtrl.text.trim());
                    final c = double.tryParse(costCtrl.text.trim());
                    final r = double.tryParse(rateCtrl.text.trim()) ??
                        provider.effectiveRate;
                    if (v == null || c == null || r <= 0) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('请填写有效的数值')),
                      );
                      return;
                    }
                    await provider.upsertManualHistory(
                      date: dateStr,
                      totalValueCny: v,
                      totalCostCny: c,
                      usdCnyRate: r,
                    );
                    if (ctx.mounted) Navigator.of(ctx).pop();
                  },
                  child: const Text('保存'),
                ),
              ],
            );
          },
        );
      },
    );

    valueCtrl.dispose();
    costCtrl.dispose();
    rateCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<PortfolioProvider>();
    final isUsd = provider.displayUsd;
    final symbol = provider.displaySymbol;
    final filtered = _filterHistory(provider.history);

    final mode = !_isProfitMode
        ? ChartDisplayMode.totalValue
        : (_profitAsRate
            ? ChartDisplayMode.profitRate
            : ChartDisplayMode.profitAmount);

    final latest = filtered.isNotEmpty ? filtered.last : null;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('资产与收益曲线'),
        backgroundColor: AppColors.background,
        elevation: 0,
        scrolledUnderElevation: 0,
        actions: [
          Center(
            child: CurrencySwitcher(
              isUsd: isUsd,
              onToggle: provider.toggleDisplayCurrency,
            ),
          ),
          IconButton(
            tooltip: '补录历史点位',
            icon: const Icon(Icons.edit_calendar_outlined),
            onPressed: () => _showUpsertHistoryDialog(),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          // 主模式切换
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('总市值曲线')),
              ButtonSegment(value: true, label: Text('累计收益曲线')),
            ],
            selected: {_isProfitMode},
            onSelectionChanged: (v) {
              setState(() => _isProfitMode = v.first);
            },
          ),
          const SizedBox(height: 12),

          // 收益曲线子切换
          if (_isProfitMode)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                children: [
                  ChoiceChip(
                    label: const Text('累计盈亏金额'),
                    selected: !_profitAsRate,
                    onSelected: (_) => setState(() => _profitAsRate = false),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('累计收益率 (%)'),
                    selected: _profitAsRate,
                    onSelected: (_) => setState(() => _profitAsRate = true),
                  ),
                ],
              ),
            ),

          // 仅 1 条记录提示
          if (filtered.length == 1)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 18,
                    color: AppColors.primary,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '持续刷新或更新资产后自动形成曲线，也可点击右上角补录历史点位。',
                      style: TextStyle(fontSize: 12, color: AppColors.primary),
                    ),
                  ),
                ],
              ),
            ),

          // 图表主卡片
          Container(
            padding: const EdgeInsets.fromLTRB(12, 16, 16, 12),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.border.withValues(alpha: 0.7)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (latest != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 8, bottom: 12),
                    child: Wrap(
                      spacing: 16,
                      runSpacing: 6,
                      children: [
                        _LegendValue(
                          color: AppColors.primary,
                          label: '总市值',
                          value: AppFormatters.money(
                            latest.totalValue(isUsd),
                            symbol: symbol,
                          ),
                        ),
                        _LegendValue(
                          color: AppColors.textSecondary,
                          label: '总成本(虚线)',
                          value: AppFormatters.money(
                            latest.totalCost(isUsd),
                            symbol: symbol,
                          ),
                        ),
                        _LegendValue(
                          color: AppColors.byValue(latest.totalProfit(isUsd)),
                          label: '累计盈亏',
                          value:
                              '${AppFormatters.money(latest.totalProfit(isUsd), symbol: symbol, signed: true)} (${AppFormatters.percent(latest.profitRate(isUsd))})',
                        ),
                      ],
                    ),
                  ),
                SizedBox(
                  height: 270,
                  child: PortfolioChart(
                    history: filtered,
                    isUsd: isUsd,
                    mode: mode,
                  ),
                ),
                const SizedBox(height: 14),
                // 时间范围筛选
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: ChartRange.values.map((r) {
                      final selected = _range == r;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(r.label,
                              style: const TextStyle(fontSize: 12)),
                          selected: selected,
                          onSelected: (_) => setState(() => _range = r),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 18),
          Row(
            children: [
              const Text(
                '历史点位记录',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: () => _showUpsertHistoryDialog(),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('补录点位'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (filtered.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: Text(
                  '暂无历史记录',
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
                ),
              ),
            )
          else
            ...filtered.reversed.map((item) {
              final p = item.totalProfit(isUsd);
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: AppColors.card,
                  borderRadius: BorderRadius.circular(12),
                  border:
                      Border.all(color: AppColors.border.withValues(alpha: 0.6)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.date,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '成本 ${AppFormatters.money(item.totalCost(isUsd), symbol: symbol)} · 汇率 ${item.usdCnyRate.toStringAsFixed(4)}',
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
                          AppFormatters.money(
                            item.totalValue(isUsd),
                            symbol: symbol,
                          ),
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        Text(
                          '${AppFormatters.money(p, symbol: symbol, signed: true)} (${AppFormatters.percent(item.profitRate(isUsd))})',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.byValue(p),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(width: 4),
                    PopupMenuButton<String>(
                      icon: const Icon(
                        Icons.more_vert_rounded,
                        size: 18,
                        color: AppColors.textSecondary,
                      ),
                      onSelected: (action) async {
                        if (action == 'edit') {
                          await _showUpsertHistoryDialog(initial: item);
                        } else if (action == 'delete') {
                          await provider.deleteHistoryPoint(item.date);
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'edit', child: Text('编辑')),
                        PopupMenuItem(value: 'delete', child: Text('删除')),
                      ],
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _LegendValue extends StatelessWidget {
  const _LegendValue({
    required this.color,
    required this.label,
    required this.value,
  });

  final Color color;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          '$label $value',
          style: const TextStyle(
            fontSize: 11,
            color: AppColors.textSecondary,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}
