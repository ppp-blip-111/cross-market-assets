import 'package:flutter/material.dart';
import '../utils/formatters.dart';

/// 首页顶部总资产看板卡片
class SummaryCard extends StatelessWidget {
  const SummaryCard({
    super.key,
    required this.currencySymbol,
    required this.totalValue,
    required this.totalCost,
    required this.totalProfit,
    required this.totalProfitRate,
    required this.dailyProfit,
    required this.usdCnyRate,
    required this.isManualRate,
    required this.onTapRate,
    this.hideAmounts = false,
    this.onToggleHide,
  });

  final String currencySymbol;
  final double totalValue;
  final double totalCost;
  final double totalProfit;
  final double totalProfitRate;
  final double dailyProfit;
  final double usdCnyRate;
  final bool isManualRate;
  final VoidCallback onTapRate;
  final bool hideAmounts;
  final VoidCallback? onToggleHide;

  @override
  Widget build(BuildContext context) {
    final profitColor = AppColors.byValue(totalProfit);
    final dailyColor = AppColors.byValue(dailyProfit);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border.withValues(alpha: 0.7)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                '总资产市值',
                style: TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w500,
                ),
              ),
              if (onToggleHide != null) ...[
                const SizedBox(width: 6),
                GestureDetector(
                  onTap: onToggleHide,
                  child: Icon(
                    hideAmounts
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    size: 17,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
              const Spacer(),
              GestureDetector(
                onTap: onTapRate,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.background,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'USD/CNY ${usdCnyRate.toStringAsFixed(4)}${isManualRate ? ' (手动)' : ''}',
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            hideAmounts
                ? '$currencySymbol ****'
                : AppFormatters.money(totalValue, symbol: currencySymbol),
            style: const TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 16),
          const Divider(height: 1, color: AppColors.border),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _MetricItem(
                  label: '总成本',
                  value: hideAmounts
                      ? '****'
                      : AppFormatters.money(totalCost, symbol: currencySymbol),
                  valueColor: AppColors.textPrimary,
                ),
              ),
              Expanded(
                child: _MetricItem(
                  label: '累计盈亏',
                  value: hideAmounts
                      ? '****'
                      : AppFormatters.money(
                          totalProfit,
                          symbol: currencySymbol,
                          signed: true,
                        ),
                  subValue: AppFormatters.percent(totalProfitRate),
                  valueColor: profitColor,
                ),
              ),
              Expanded(
                child: _MetricItem(
                  label: '今日盈亏',
                  value: hideAmounts
                      ? '****'
                      : AppFormatters.money(
                          dailyProfit,
                          symbol: currencySymbol,
                          signed: true,
                        ),
                  valueColor: dailyColor,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MetricItem extends StatelessWidget {
  const _MetricItem({
    required this.label,
    required this.value,
    required this.valueColor,
    this.subValue,
  });

  final String label;
  final String value;
  final String? subValue;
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
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: valueColor,
          ),
        ),
        if (subValue != null) ...[
          const SizedBox(height: 2),
          Text(
            subValue!,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: valueColor,
            ),
          ),
        ],
      ],
    );
  }
}
