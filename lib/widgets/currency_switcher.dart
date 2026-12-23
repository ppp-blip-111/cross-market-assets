import 'package:flutter/material.dart';
import '../utils/formatters.dart';

/// 顶部一键切换币种胶囊按钮：CNY (¥) / USD ($)
class CurrencySwitcher extends StatelessWidget {
  const CurrencySwitcher({
    super.key,
    required this.isUsd,
    required this.onToggle,
  });

  final bool isUsd;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.primary.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onToggle,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.currency_exchange_rounded,
                size: 15,
                color: AppColors.primary,
              ),
              const SizedBox(width: 6),
              Text(
                isUsd ? 'USD (\$)' : 'CNY (¥)',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
