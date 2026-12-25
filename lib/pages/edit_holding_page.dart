import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/holding.dart';
import '../providers/portfolio_provider.dart';
import '../utils/formatters.dart';

/// 录入模式：按市值与盈亏反推 vs 按持有份额与成本单价
enum HoldingInputMode { valueAndProfit, sharesAndCost }

/// 新增持仓 / 资产更新页面（支持双模式录入）
class EditHoldingPage extends StatefulWidget {
  const EditHoldingPage({
    super.key,
    this.existingHolding,
  });

  final Holding? existingHolding;

  bool get isUpdateMode => existingHolding != null;

  @override
  State<EditHoldingPage> createState() => _EditHoldingPageState();
}

class _EditHoldingPageState extends State<EditHoldingPage> {
  final _formKey = GlobalKey<FormState>();
  late MarketType _market;
  HoldingInputMode _inputMode = HoldingInputMode.valueAndProfit;

  late TextEditingController _codeController;
  late TextEditingController _nameController;
  late TextEditingController _sourceController;
  late TextEditingController _valueController;
  late TextEditingController _profitController;
  late TextEditingController _sharesController;
  late TextEditingController _costPriceController;
  late TextEditingController _priceController;

  bool _isFetchingQuote = false;
  bool _isSaving = false;
  double? _fetchedPrevClose;

  static const List<String> _presetSources = [
    '支付宝',
    '天天基金',
    'HSBC',
    'ZA Bank',
    '盈透证券',
    '长桥',
  ];

  @override
  void initState() {
    super.initState();
    final existing = widget.existingHolding;
    _market = existing?.market ?? MarketType.cnFund;
    _codeController = TextEditingController(text: existing?.code ?? '');
    _nameController = TextEditingController(text: existing?.name ?? '');
    _sourceController = TextEditingController(text: existing?.source ?? '支付宝');
    _valueController = TextEditingController(
      text: existing != null ? existing.currentValue.toStringAsFixed(2) : '',
    );
    _profitController = TextEditingController(
      text: existing != null ? existing.totalProfit.toStringAsFixed(2) : '',
    );
    _sharesController = TextEditingController(
      text: existing != null ? existing.lockedShares.toStringAsFixed(4) : '',
    );
    final existingCostPrice = (existing != null && existing.lockedShares > 0)
        ? existing.lockedCost / existing.lockedShares
        : null;
    _costPriceController = TextEditingController(
      text: existingCostPrice != null
          ? existingCostPrice.toStringAsFixed(4)
          : '',
    );
    _priceController = TextEditingController(
      text: existing != null ? existing.latestPrice.toStringAsFixed(4) : '',
    );

    _valueController.addListener(_onInputChanged);
    _profitController.addListener(_onInputChanged);
    _sharesController.addListener(_onInputChanged);
    _costPriceController.addListener(_onInputChanged);
    _priceController.addListener(_onInputChanged);
  }

  void _onInputChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _codeController.dispose();
    _nameController.dispose();
    _sourceController.dispose();
    _valueController.dispose();
    _profitController.dispose();
    _sharesController.dispose();
    _costPriceController.dispose();
    _priceController.dispose();
    super.dispose();
  }

  Future<void> _fetchQuote() async {
    final code = _codeController.text.trim();
    if (code.isEmpty) {
      _showMessage('请先输入标的代码');
      return;
    }

    setState(() => _isFetchingQuote = true);
    try {
      final quote = await context
          .read<PortfolioProvider>()
          .fetchSingleQuote(_market, code);
      if (!mounted) return;
      if (_nameController.text.trim().isEmpty && quote.name.isNotEmpty) {
        _nameController.text = quote.name;
      }
      _priceController.text = quote.latestPrice.toStringAsFixed(4);
      _fetchedPrevClose = quote.prevClose;
      _showMessage('已获取 ${quote.name} 最新价: ${quote.latestPrice}');
    } catch (e) {
      if (mounted) _showMessage('获取行情失败: $e');
    } finally {
      if (mounted) setState(() => _isFetchingQuote = false);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    final priceText = _priceController.text.trim();
    final price = priceText.isEmpty ? null : double.tryParse(priceText);
    if (priceText.isNotEmpty && (price == null || price <= 0)) {
      _showMessage('当前/快照价格必须为大于 0 的数字（或留空自动获取）');
      return;
    }

    final provider = context.read<PortfolioProvider>();
    setState(() => _isSaving = true);
    try {
      if (_inputMode == HoldingInputMode.valueAndProfit) {
        final value = double.tryParse(_valueController.text.trim());
        final profit = double.tryParse(_profitController.text.trim());
        if (value == null || profit == null) {
          _showMessage('请输入有效的市值与盈亏金额');
          return;
        }
        await provider.saveHoldingBySnapshot(
          existingId: widget.existingHolding?.id,
          market: _market,
          code: _codeController.text.trim(),
          name: _nameController.text.trim(),
          source: _sourceController.text.trim(),
          snapshotValue: value,
          snapshotProfit: profit,
          snapshotPrice: price,
          prevCloseHint: _fetchedPrevClose,
        );
      } else {
        final shares = double.tryParse(_sharesController.text.trim());
        final costPrice = double.tryParse(_costPriceController.text.trim());
        if (shares == null || shares <= 0 || costPrice == null) {
          _showMessage('请输入有效的持有份额与成本单价');
          return;
        }
        await provider.saveHoldingBySharesAndCost(
          existingId: widget.existingHolding?.id,
          market: _market,
          code: _codeController.text.trim(),
          name: _nameController.text.trim(),
          source: _sourceController.text.trim(),
          shares: shares,
          costPrice: costPrice,
          currentPrice: price,
          prevCloseHint: _fetchedPrevClose,
        );
      }

      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) _showMessage('保存失败: $e');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _showMessage(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  @override
  Widget build(BuildContext context) {
    final symbol = _market.symbol;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(widget.isUpdateMode ? '资产更新' : '新增持仓'),
        backgroundColor: AppColors.background,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            // 市场与标的
            _SectionCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '市场与标的',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SegmentedButton<MarketType>(
                    segments: const [
                      ButtonSegment(
                        value: MarketType.cnFund,
                        label: Text('国内基金 (CNY)'),
                      ),
                      ButtonSegment(
                        value: MarketType.usStock,
                        label: Text('美股/ETF (USD)'),
                      ),
                    ],
                    selected: {_market},
                    onSelectionChanged: widget.isUpdateMode
                        ? null
                        : (selected) {
                            setState(() {
                              _market = selected.first;
                              if (_sourceController.text.trim().isEmpty ||
                                  _sourceController.text == '支付宝' ||
                                  _sourceController.text == 'HSBC') {
                                _sourceController.text =
                                    _market == MarketType.cnFund
                                        ? '支付宝'
                                        : 'HSBC';
                              }
                            });
                          },
                  ),
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _codeController,
                          enabled: !widget.isUpdateMode,
                          textCapitalization: TextCapitalization.characters,
                          decoration: InputDecoration(
                            labelText: '标的代码',
                            hintText: _market == MarketType.cnFund
                                ? '例如 021000'
                                : '例如 QQQM',
                            border: const OutlineInputBorder(),
                          ),
                          validator: (v) {
                            if (v == null || v.trim().isEmpty) {
                              return '请输入标的代码';
                            }
                            return null;
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(
                        height: 56,
                        child: OutlinedButton.icon(
                          onPressed: _isFetchingQuote ? null : _fetchQuote,
                          icon: _isFetchingQuote
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.sync_rounded, size: 18),
                          label: const Text('查净值'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _nameController,
                    decoration: const InputDecoration(
                      labelText: '标的名称（可选，留空自动拉取）',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _sourceController,
                    decoration: const InputDecoration(
                      labelText: '持仓来源',
                      hintText: '例如 支付宝 / 天天基金 / HSBC / ZA Bank',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) {
                        return '请输入来源标签';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: _presetSources.map((src) {
                      final selected = _sourceController.text.trim() == src;
                      return ChoiceChip(
                        label: Text(src, style: const TextStyle(fontSize: 12)),
                        selected: selected,
                        onSelected: (_) {
                          setState(() => _sourceController.text = src);
                        },
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // 录入方式切换与金额输入
            _SectionCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '资产录入（${_market.currency} 原币）',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SegmentedButton<HoldingInputMode>(
                    segments: const [
                      ButtonSegment(
                        value: HoldingInputMode.valueAndProfit,
                        label: Text('按市值与盈亏'),
                      ),
                      ButtonSegment(
                        value: HoldingInputMode.sharesAndCost,
                        label: Text('按份额与成本价'),
                      ),
                    ],
                    selected: {_inputMode},
                    onSelectionChanged: (selected) {
                      setState(() => _inputMode = selected.first);
                    },
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _inputMode == HoldingInputMode.valueAndProfit
                        ? '对照券商或基金 App 填入当前市值与累计盈亏，系统自动反推并锁定份额与成本。'
                        : '直接填入持有份额与持仓成本单价，系统自动计算总成本，并结合最新价计算市值与盈亏。',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (_inputMode == HoldingInputMode.valueAndProfit) ...[
                    TextFormField(
                      controller: _valueController,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: '当前原币市值 ($symbol)',
                        hintText: '例如 10000.00',
                        border: const OutlineInputBorder(),
                      ),
                      validator: (v) {
                        if (_inputMode != HoldingInputMode.valueAndProfit) {
                          return null;
                        }
                        final num = double.tryParse((v ?? '').trim());
                        if (num == null || num < 0) return '请输入有效的非负市值';
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _profitController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                        signed: true,
                      ),
                      decoration: InputDecoration(
                        labelText: '当前原币累计盈亏 ($symbol)',
                        hintText: '盈利填正数，亏损填负数，例如 -320.50',
                        border: const OutlineInputBorder(),
                      ),
                      validator: (v) {
                        if (_inputMode != HoldingInputMode.valueAndProfit) {
                          return null;
                        }
                        final num = double.tryParse((v ?? '').trim());
                        if (num == null) return '请输入有效的盈亏金额';
                        return null;
                      },
                    ),
                  ] else ...[
                    TextFormField(
                      controller: _sharesController,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: '持有份额 / 股数',
                        hintText: '例如 100 或 1234.56',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) {
                        if (_inputMode != HoldingInputMode.sharesAndCost) {
                          return null;
                        }
                        final num = double.tryParse((v ?? '').trim());
                        if (num == null || num <= 0) return '请输入大于 0 的份额/股数';
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _costPriceController,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: '持仓成本单价 ($symbol)',
                        hintText: '例如 250.50',
                        prefixText: '$symbol ',
                        border: const OutlineInputBorder(),
                      ),
                      validator: (v) {
                        if (_inputMode != HoldingInputMode.sharesAndCost) {
                          return null;
                        }
                        final num = double.tryParse((v ?? '').trim());
                        if (num == null || num < 0) return '请输入有效的非负成本单价';
                        return null;
                      },
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _priceController,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: _inputMode == HoldingInputMode.valueAndProfit
                          ? '快照日净值 / 股价（可选，留空保存时自动拉取）'
                          : '当前净值 / 股价（可选，留空保存时自动拉取）',
                      hintText: '例如 1.2345',
                      prefixText: '$symbol ',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // 实时预览区
            _buildPreviewCard(symbol),
            const SizedBox(height: 24),

            SizedBox(
              height: 50,
              child: FilledButton(
                onPressed: _isSaving ? null : _save,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _isSaving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        widget.isUpdateMode ? '确认更新资产' : '保存持仓',
                        style: const TextStyle(
                          fontSize: 16,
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

  Widget _buildPreviewCard(String symbol) {
    final prc = double.tryParse(_priceController.text.trim());

    if (_inputMode == HoldingInputMode.valueAndProfit) {
      final val = double.tryParse(_valueController.text.trim());
      final prof = double.tryParse(_profitController.text.trim());
      final previewShares =
          (val != null && prc != null && prc > 0) ? val / prc : null;
      final previewCost = (val != null && prof != null) ? val - prof : null;

      return _PreviewContainer(
        children: [
          _PreviewItem(
            label: '预估锁定份额',
            value: previewShares != null
                ? AppFormatters.shares(previewShares)
                : '待自动获取价格',
          ),
          _PreviewItem(
            label: '预估锁定成本',
            value: previewCost != null
                ? AppFormatters.money(previewCost, symbol: symbol)
                : '--',
          ),
        ],
      );
    }

    final shares = double.tryParse(_sharesController.text.trim());
    final costPrice = double.tryParse(_costPriceController.text.trim());
    final totalCost =
        (shares != null && costPrice != null) ? shares * costPrice : null;
    final estValue =
        (shares != null && prc != null && prc > 0) ? shares * prc : null;
    final estProfit =
        (estValue != null && totalCost != null) ? estValue - totalCost : null;

    return _PreviewContainer(
      children: [
        _PreviewItem(
          label: '预估总成本',
          value: totalCost != null
              ? AppFormatters.money(totalCost, symbol: symbol)
              : '--',
        ),
        _PreviewItem(
          label: '预估当前市值',
          value: estValue != null
              ? AppFormatters.money(estValue, symbol: symbol)
              : '待自动获取价格',
        ),
        _PreviewItem(
          label: '预估累计盈亏',
          value: estProfit != null
              ? AppFormatters.money(estProfit, symbol: symbol, signed: true)
              : '--',
          valueColor: estProfit != null
              ? AppColors.byValue(estProfit)
              : AppColors.textPrimary,
        ),
      ],
    );
  }
}

class _PreviewContainer extends StatelessWidget {
  const _PreviewContainer({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.primary.withValues(alpha: 0.2),
        ),
      ),
      child: Row(
        children: children.map((w) => Expanded(child: w)).toList(),
      ),
    );
  }
}

class _PreviewItem extends StatelessWidget {
  const _PreviewItem({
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

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border.withValues(alpha: 0.7)),
      ),
      child: child,
    );
  }
}
