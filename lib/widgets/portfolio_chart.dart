import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../models/portfolio_history.dart';
import '../utils/formatters.dart';

enum ChartDisplayMode { totalValue, profitAmount, profitRate }

/// 全屏分析页的核心曲线组件（基于 fl_chart）
class PortfolioChart extends StatelessWidget {
  const PortfolioChart({
    super.key,
    required this.history,
    required this.isUsd,
    required this.mode,
  });

  final List<PortfolioHistory> history;
  final bool isUsd;
  final ChartDisplayMode mode;

  @override
  Widget build(BuildContext context) {
    if (history.isEmpty) {
      return const Center(
        child: Text(
          '当前时间范围内暂无历史数据',
          style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
        ),
      );
    }

    final symbol = isUsd ? '\$' : '¥';
    final valueSpots = <FlSpot>[];
    final costSpots = <FlSpot>[];
    final profitSpots = <FlSpot>[];

    double minY = double.infinity;
    double maxY = double.negativeInfinity;

    for (var i = 0; i < history.length; i++) {
      final item = history[i];
      final x = i.toDouble();

      if (mode == ChartDisplayMode.totalValue) {
        final v = item.totalValue(isUsd);
        final c = item.totalCost(isUsd);
        valueSpots.add(FlSpot(x, v));
        costSpots.add(FlSpot(x, c));
        if (v < minY) minY = v;
        if (c < minY) minY = c;
        if (v > maxY) maxY = v;
        if (c > maxY) maxY = c;
      } else if (mode == ChartDisplayMode.profitAmount) {
        final p = item.totalProfit(isUsd);
        profitSpots.add(FlSpot(x, p));
        if (p < minY) minY = p;
        if (p > maxY) maxY = p;
      } else {
        final r = item.profitRate(isUsd) * 100;
        profitSpots.add(FlSpot(x, r));
        if (r < minY) minY = r;
        if (r > maxY) maxY = r;
      }
    }

    // 收益曲线始终包含 0 轴参考线
    if (mode != ChartDisplayMode.totalValue) {
      if (minY > 0) minY = 0;
      if (maxY < 0) maxY = 0;
    }

    if (minY == maxY) {
      minY = minY - 1;
      maxY = maxY + 1;
    } else {
      final pad = (maxY - minY) * 0.14;
      minY -= pad;
      maxY += pad;
    }

    final latestProfit = history.last.totalProfit(isUsd);
    final profitLineColor =
        latestProfit >= 0 ? AppColors.profit : AppColors.loss;

    return LineChart(
      LineChartData(
        minX: 0,
        maxX: history.length == 1 ? 1 : (history.length - 1).toDouble(),
        minY: minY,
        maxY: maxY,
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          getDrawingHorizontalLine: (value) => FlLine(
            color: AppColors.border.withValues(alpha: 0.8),
            strokeWidth: 1,
          ),
        ),
        extraLinesData: mode != ChartDisplayMode.totalValue
            ? ExtraLinesData(
                horizontalLines: [
                  HorizontalLine(
                    y: 0,
                    color: AppColors.textSecondary.withValues(alpha: 0.7),
                    strokeWidth: 1.2,
                    dashArray: [5, 4],
                  ),
                ],
              )
            : null,
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 56,
              getTitlesWidget: (value, meta) {
                if (value == meta.min || value == meta.max) {
                  return const SizedBox.shrink();
                }
                final text = mode == ChartDisplayMode.profitRate
                    ? '${value.toStringAsFixed(1)}%'
                    : _compactNumber(value, symbol);
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Text(
                    text,
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      fontSize: 10,
                      color: AppColors.textSecondary,
                    ),
                  ),
                );
              },
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 26,
              interval: _calcXInterval(history.length),
              getTitlesWidget: (value, meta) {
                final idx = value.round();
                if (idx < 0 || idx >= history.length) {
                  return const SizedBox.shrink();
                }
                final date = history[idx].date;
                final shortDate = date.length >= 10 ? date.substring(5) : date;
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    shortDate,
                    style: const TextStyle(
                      fontSize: 10,
                      color: AppColors.textSecondary,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        lineTouchData: LineTouchData(
          handleBuiltInTouches: true,
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => const Color(0xFF0F172A),
            tooltipRoundedRadius: 10,
            fitInsideHorizontally: true,
            fitInsideVertically: true,
            getTooltipItems: (touchedSpots) {
              if (touchedSpots.isEmpty) return [];
              final idx = touchedSpots.first.x.round();
              if (idx < 0 || idx >= history.length) {
                return List.filled(touchedSpots.length, null);
              }
              final item = history[idx];
              final tooltipText = [
                item.date,
                '总市值: ${AppFormatters.money(item.totalValue(isUsd), symbol: symbol)}',
                '总成本: ${AppFormatters.money(item.totalCost(isUsd), symbol: symbol)}',
                '累计盈亏: ${AppFormatters.money(item.totalProfit(isUsd), symbol: symbol, signed: true)} (${AppFormatters.percent(item.profitRate(isUsd))})',
                '汇率: ${item.usdCnyRate.toStringAsFixed(4)}',
              ].join('\n');

              return List.generate(touchedSpots.length, (i) {
                if (i == 0) {
                  return LineTooltipItem(
                    tooltipText,
                    const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      height: 1.45,
                    ),
                  );
                }
                return null;
              });
            },
          ),
        ),
        lineBarsData: mode == ChartDisplayMode.totalValue
            ? [
                // 总市值：实线主题色
                LineChartBarData(
                  spots: valueSpots,
                  isCurved: history.length > 2,
                  color: AppColors.primary,
                  barWidth: 2.6,
                  dotData: FlDotData(show: history.length <= 2),
                  belowBarData: BarAreaData(
                    show: true,
                    color: AppColors.primary.withValues(alpha: 0.08),
                  ),
                ),
                // 总成本：虚线灰色
                LineChartBarData(
                  spots: costSpots,
                  isCurved: false,
                  color: AppColors.textSecondary,
                  barWidth: 1.8,
                  dashArray: [6, 4],
                  dotData: FlDotData(show: history.length == 1),
                ),
              ]
            : [
                LineChartBarData(
                  spots: profitSpots,
                  isCurved: history.length > 2,
                  color: profitLineColor,
                  barWidth: 2.6,
                  dotData: FlDotData(show: history.length <= 2),
                  belowBarData: BarAreaData(
                    show: true,
                    color: profitLineColor.withValues(alpha: 0.08),
                  ),
                ),
              ],
      ),
    );
  }

  double _calcXInterval(int length) {
    if (length <= 4) return 1;
    return (length / 4).ceilToDouble();
  }

  String _compactNumber(double value, String symbol) {
    final abs = value.abs();
    final sign = value < 0 ? '-' : '';
    if (abs >= 1000000) {
      return '$sign$symbol${(abs / 1000000).toStringAsFixed(1)}M';
    }
    if (abs >= 10000) {
      return '$sign$symbol${(abs / 1000).toStringAsFixed(0)}k';
    }
    return '$sign$symbol${abs.toStringAsFixed(0)}';
  }
}
