import 'package:flutter/material.dart';
import '../models/holding.dart';
import '../utils/formatters.dart';

/// 持仓列表单条卡片（严格按原币展示，支持单卡隐私脱敏与快捷调仓）
class HoldingCard extends StatelessWidget {
  const HoldingCard({
    super.key,
    required this.holding,
    required this.onTap,
    this.hideAmounts = false,
    this.onToggleHide,
    this.onAdjust,
  });

  final Holding holding;
  final VoidCallback onTap;
  final bool hideAmounts;
  final VoidCallback? onToggleHide;
  final VoidCallback? onAdjust;

  @override
  Widget build(BuildContext context) {
    final profitColor = AppColors.byValue(holding.totalProfit);
    final dailyColor = AppColors.byValue(holding.dailyProfit);
    final symbol = holding.currencySymbol;

    return Material(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border.withValues(alpha: 0.7)),
          ),
          child: Column(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                holding.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            _SourceBadge(label: holding.source),
                            if (onToggleHide != null) ...[
                              const SizedBox(width: 4),
                              GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: onToggleHide,
                                child: Padding(
                                  padding: const EdgeInsets.all(2),
                                  child: Icon(
                                    hideAmounts
                                        ? Icons.visibility_off_outlined
                                        : Icons.visibility_outlined,
                                    size: 15,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${holding.code} · ${holding.market.label} · 现价 ${AppFormatters.price(holding.latestPrice, symbol: symbol)}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        hideAmounts
                            ? '$symbol ****'
                            : AppFormatters.money(
                                holding.currentValue,
                                symbol: symbol,
                              ),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        hideAmounts
                            ? '**** (${AppFormatters.percent(holding.profitRate)})'
                            : '${AppFormatters.money(holding.totalProfit, symbol: symbol, signed: true)} (${AppFormatters.percent(holding.profitRate)})',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: profitColor,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      hideAmounts
                          ? '份额 **** · 成本 ****'
                          : '份额 ${AppFormatters.shares(holding.lockedShares)} · 成本 ${AppFormatters.money(holding.lockedCost, symbol: symbol)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    hideAmounts
                        ? '今日 ****'
                        : '今日 ${AppFormatters.money(holding.dailyProfit, symbol: symbol, signed: true)}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: dailyColor,
                    ),
                  ),
                  if (onAdjust != null) ...[
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: onAdjust,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          '加减仓',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SourceBadge extends StatelessWidget {
  const _SourceBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w500,
          color: AppColors.primary,
        ),
      ),
    );
  }
}
