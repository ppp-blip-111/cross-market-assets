import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/holding.dart';
import '../providers/portfolio_provider.dart';
import '../utils/formatters.dart';

/// 弹出增量调仓（加仓买入 / 减仓卖出）底部弹窗
Future<bool?> showTradeAdjustSheet(
  BuildContext context,
  Holding holding,
) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.card,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => TradeAdjustSheet(holding: holding),
  );
}

class TradeAdjustSheet extends StatefulWidget {
  const TradeAdjustSheet({super.key, required this.holding});

  final Holding holding;

  @override
  State<TradeAdjustSheet> createState() => _TradeAdjustSheetState();
}

class _TradeAdjustSheetState extends State<TradeAdjustSheet> {
  bool _isBuy = true;
  late bool _isByAmount; // 国内基金默认按金额，美股默认按份额
  late TextEditingController _amountOrSharesCtrl;
  late TextEditingController _priceCtrl;

  bool _isFetching = false;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _isByAmount = widget.holding.market == MarketType.cnFund;
    _amountOrSharesCtrl = TextEditingController();
    _priceCtrl = TextEditingController(
      text: widget.holding.latestPrice > 0
          ? widget.holding.latestPrice.toStringAsFixed(4)
          : '',
    );
    _amountOrSharesCtrl.addListener(_refreshPreview);
    _priceCtrl.addListener(_refreshPreview);
  }

  void _refreshPreview() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _amountOrSharesCtrl.dispose();
    _priceCtrl.dispose();
    super.dispose();
  }

  Future<void> _refreshQuote() async {
    setState(() => _isFetching = true);
    try {
      final quote = await context.read<PortfolioProvider>().fetchSingleQuote(
            widget.holding.market,
            widget.holding.code,
          );
      if (!mounted) return;
      _priceCtrl.text = quote.latestPrice.toStringAsFixed(4);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('获取最新价失败: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isFetching = false);
    }
  }

  Future<void> _submit() async {
    final inputVal = double.tryParse(_amountOrSharesCtrl.text.trim());
    final priceVal = double.tryParse(_priceCtrl.text.trim());

    if (inputVal == null || inputVal <= 0) {
      _showMsg('请输入大于 0 的${_isByAmount ? '金额' : '份额/股数'}');
      return;
    }
    if (priceVal == null || priceVal <= 0) {
      _showMsg('请输入大于 0 的成交单价');
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      await context.read<PortfolioProvider>().adjustHoldingPosition(
            holdingId: widget.holding.id,
            isBuy: _isBuy,
            isByAmount: _isByAmount,
            inputValue: inputVal,
            tradePrice: priceVal,
          );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) _showMsg('$e');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _showMsg(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.holding;
    final symbol = h.currencySymbol;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    final inputVal = double.tryParse(_amountOrSharesCtrl.text.trim());
    final priceVal = double.tryParse(_priceCtrl.text.trim());
    double? deltaShares;
    double? afterShares;
    double? afterCost;

    if (inputVal != null &&
        inputVal > 0 &&
        priceVal != null &&
        priceVal > 0) {
      deltaShares = _isByAmount ? (inputVal / priceVal) : inputVal;
      final deltaAmount = _isByAmount ? inputVal : (inputVal * priceVal);
      if (_isBuy) {
        afterShares = h.lockedShares + deltaShares;
        afterCost = h.lockedCost + deltaAmount;
      } else {
        afterShares = (h.lockedShares - deltaShares).clamp(0.0, double.infinity);
        final avgCost =
            h.lockedShares > 0 ? h.lockedCost / h.lockedShares : 0.0;
        afterCost =
            afterShares <= 1e-6 ? 0.0 : (h.lockedCost - deltaShares * avgCost);
      }
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${h.name} (${h.source})',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '当前持有 ${AppFormatters.shares(h.lockedShares)} 份 · 成本 ${AppFormatters.money(h.lockedCost, symbol: symbol)}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // 买入 / 卖出切换
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(
                    value: true,
                    icon: Icon(Icons.add_circle_outline_rounded, size: 17),
                    label: Text('买入 (加仓)'),
                  ),
                  ButtonSegment(
                    value: false,
                    icon: Icon(Icons.remove_circle_outline_rounded, size: 17),
                    label: Text('卖出 (减仓)'),
                  ),
                ],
                selected: {_isBuy},
                onSelectionChanged: (v) => setState(() => _isBuy = v.first),
              ),
            ),
            const SizedBox(height: 12),

            // 按金额 / 按份额切换
            Row(
              children: [
                ChoiceChip(
                  label: const Text('按金额'),
                  selected: _isByAmount,
                  onSelected: (_) => setState(() => _isByAmount = true),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('按份额 / 股数'),
                  selected: !_isByAmount,
                  onSelected: (_) => setState(() => _isByAmount = false),
                ),
              ],
            ),
            const SizedBox(height: 12),

            TextField(
              controller: _amountOrSharesCtrl,
              autofocus: true,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: _isByAmount
                    ? '${_isBuy ? '加仓' : '卖出'}金额 ($symbol)'
                    : '${_isBuy ? '买入' : '卖出'}份额 / 股数',
                hintText: _isByAmount ? '例如 1000.00' : '例如 10',
                prefixText: _isByAmount ? '$symbol ' : null,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),

            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _priceCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: '成交单价（默认最新价，可修改）',
                      prefixText: '$symbol ',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  height: 54,
                  child: OutlinedButton(
                    onPressed: _isFetching ? null : _refreshQuote,
                    child: _isFetching
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('现价'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // 预览区
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _MiniInfo(
                      label: _isBuy ? '本次增加份额' : '本次卖出份额',
                      value: deltaShares != null
                          ? AppFormatters.shares(deltaShares)
                          : '--',
                    ),
                  ),
                  Expanded(
                    child: _MiniInfo(
                      label: '调仓后总份额',
                      value: afterShares != null
                          ? AppFormatters.shares(afterShares)
                          : '--',
                    ),
                  ),
                  Expanded(
                    child: _MiniInfo(
                      label: '调仓后总成本',
                      value: afterCost != null
                          ? AppFormatters.money(afterCost, symbol: symbol)
                          : '--',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton(
                onPressed: _isSubmitting ? null : _submit,
                style: FilledButton.styleFrom(
                  backgroundColor:
                      _isBuy ? AppColors.profit : AppColors.primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: _isSubmitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        _isBuy ? '确认买入加仓' : '确认卖出减仓',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniInfo extends StatelessWidget {
  const _MiniInfo({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
      ],
    );
  }
}
