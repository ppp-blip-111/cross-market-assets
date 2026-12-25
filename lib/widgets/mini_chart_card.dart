import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../models/portfolio_history.dart';
import '../utils/formatters.dart';

/// 首页嵌入的简洁趋势图入口卡片
class MiniChartCard extends StatelessWidget {
  const MiniChartCard({
    super.key,
    required this.history,
    required this.isUsd,
    required this.onTap,
    this.hideAmounts = false,
  });

  final List<PortfolioHistory> history;
  final bool isUsd;
  final VoidCallback onTap;
  final bool hideAmounts;

  @override
  Widget build(BuildContext context) {
    final symbol = isUsd ? '\$' : '¥';
    final latest = history.isNotEmpty ? history.last : null;

    return Material(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border.withValues(alpha: 0.7)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Text(
                    '资产与收益趋势',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const Spacer(),
                  if (latest != null)
                    Text(
                      hideAmounts
                          ? '最新 ****'
                          : '最新 ${AppFormatters.money(latest.totalValue(isUsd), symbol: symbol)}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  const SizedBox(width: 4),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: AppColors.textSecondary,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 82,
                child: history.isEmpty
                    ? const Center(
                        child: Text(
                          '暂无历史快照，新增持仓或下拉刷新后生成曲线',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      )
                    : _buildMiniLineChart(history, isUsd),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMiniLineChart(List<PortfolioHistory> items, bool isUsd) {
    final spots = <FlSpot>[];
    double minY = double.infinity;
    double maxY = double.negativeInfinity;

    for (var i = 0; i < items.length; i++) {
      final y = items[i].totalValue(isUsd);
      spots.add(FlSpot(i.toDouble(), y));
      if (y < minY) minY = y;
      if (y > maxY) maxY = y;
    }

    if (minY == maxY) {
      minY = minY * 0.95 - 1;
      maxY = maxY * 1.05 + 1;
    } else {
      final pad = (maxY - minY) * 0.15;
      minY -= pad;
      maxY += pad;
    }

    return LineChart(
      LineChartData(
        minX: 0,
        maxX: items.length == 1 ? 1 : (items.length - 1).toDouble(),
        minY: minY,
        maxY: maxY,
        gridData: const FlGridData(show: false),
        titlesData: const FlTitlesData(show: false),
        borderData: FlBorderData(show: false),
        lineTouchData: const LineTouchData(enabled: false),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: items.length > 2,
            color: AppColors.primary,
            barWidth: 2.4,
            isStrokeCapRound: true,
            dotData: FlDotData(show: items.length == 1),
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  AppColors.primary.withValues(alpha: 0.2),
                  AppColors.primary.withValues(alpha: 0.0),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
