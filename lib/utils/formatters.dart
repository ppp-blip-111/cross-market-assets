import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// 国内金融习惯颜色规范：红涨绿跌
class AppColors {
  static const Color background = Color(0xFFF6F7F9);
  static const Color card = Colors.white;
  static const Color primary = Color(0xFF2563EB);
  static const Color textPrimary = Color(0xFF0F172A);
  static const Color textSecondary = Color(0xFF64748B);
  static const Color border = Color(0xFFE2E8F0);

  static const Color profit = Color(0xFFE53935); // 红涨
  static const Color loss = Color(0xFF16A34A); // 绿跌
  static const Color flat = Color(0xFF64748B);

  static Color byValue(double value) {
    if (value > 0.0001) return profit;
    if (value < -0.0001) return loss;
    return flat;
  }
}

/// 数值与日期格式化工具
class AppFormatters {
  static final _moneyFormat = NumberFormat('#,##0.00', 'en_US');
  static final _priceFormat = NumberFormat('#,##0.00##', 'en_US');
  static final _shareFormat = NumberFormat('#,##0.##', 'en_US');

  static String money(double value, {String symbol = '¥', bool signed = false}) {
    final absStr = _moneyFormat.format(value.abs());
    if (signed) {
      if (value > 0.0001) return '+$symbol$absStr';
      if (value < -0.0001) return '-$symbol$absStr';
      return '$symbol$absStr';
    }
    return value < -0.0001 ? '-$symbol$absStr' : '$symbol$absStr';
  }

  static String percent(double rate, {bool signed = true}) {
    final pct = (rate * 100).toStringAsFixed(2);
    if (signed && rate > 0.00001) return '+$pct%';
    return '$pct%';
  }

  static String price(double value, {String symbol = ''}) {
    return '$symbol${_priceFormat.format(value)}';
  }

  static String shares(double value) {
    return _shareFormat.format(value);
  }

  static String todayDateKey() {
    return DateFormat('yyyy-MM-dd').format(DateTime.now());
  }

  static String shortTime(String isoString) {
    final dt = DateTime.tryParse(isoString);
    if (dt == null) return isoString;
    return DateFormat('MM-dd HH:mm').format(dt.toLocal());
  }

  static String fullDateTime(String isoString) {
    final dt = DateTime.tryParse(isoString);
    if (dt == null) return isoString;
    return DateFormat('yyyy-MM-dd HH:mm').format(dt.toLocal());
  }
}
