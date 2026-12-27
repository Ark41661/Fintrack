import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Mengevaluasi ekspresi matematika sederhana (contoh: "25000+12500", "50000*2-10000", "100000/4").
double evaluateAmountExpression(String input) {
  final cleaned = input
      .replaceAll('.', '')
      .replaceAll(',', '')
      .replaceAll('Rp', '')
      .replaceAll('×', '*')
      .replaceAll('÷', '/')
      .replaceAll(' ', '')
      .trim();
  if (cleaned.isEmpty) return 0;

  // Tokenize angka dan operator (+, -, *, /)
  final tokens = <String>[];
  final numBuf = StringBuffer();
  for (var i = 0; i < cleaned.length; i++) {
    final ch = cleaned[i];
    if ('0123456789'.contains(ch)) {
      numBuf.write(ch);
    } else if ('+-*/'.contains(ch)) {
      if (numBuf.isNotEmpty) {
        tokens.add(numBuf.toString());
        numBuf.clear();
      }
      if (tokens.isNotEmpty && !'+-*/'.contains(tokens.last)) {
        tokens.add(ch);
      }
    }
  }
  if (numBuf.isNotEmpty) tokens.add(numBuf.toString());
  if (tokens.isEmpty) return 0;
  if ('+-*/'.contains(tokens.last)) tokens.removeLast();
  if (tokens.isEmpty) return 0;

  // Pass 1: * dan /
  final values = <double>[double.tryParse(tokens.first) ?? 0];
  final ops = <String>[];
  for (var i = 1; i + 1 < tokens.length; i += 2) {
    final op = tokens[i];
    final rhs = double.tryParse(tokens[i + 1]) ?? 0;
    if (op == '*') {
      values[values.length - 1] = values.last * rhs;
    } else if (op == '/') {
      values[values.length - 1] = rhs != 0 ? values.last / rhs : 0;
    } else {
      ops.add(op);
      values.add(rhs);
    }
  }

  // Pass 2: + dan -
  var result = values.first;
  for (var i = 0; i < ops.length; i++) {
    if (ops[i] == '+') {
      result += values[i + 1];
    } else {
      result -= values[i + 1];
    }
  }
  return result < 0 ? 0 : result.roundToDouble();
}

class ThousandsFormatter extends TextInputFormatter {
  static const _maxDigits = 14;

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    var digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return const TextEditingValue(text: '');
    if (digits.length > _maxDigits) {
      digits = digits.substring(0, _maxDigits);
    }
    final n = int.tryParse(digits) ?? 0;
    final formatted = formatRupiahNoSymbol(n.toDouble());
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}

class AmountInput extends StatelessWidget {
  const AmountInput({super.key, required this.controller, this.label = 'Nominal'});
  final TextEditingController controller;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: controller,
          style: AppTheme.moneyStyle(context, fontSize: 16, fontWeight: FontWeight.w700),
          decoration: InputDecoration(
            labelText: label,
            prefixText: 'Rp ',
            hintText: '0',
          ),
          keyboardType: TextInputType.number,
          inputFormatters: [ThousandsFormatter()],
        ),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: controller,
          builder: (context, value, _) {
            if (value.text.isEmpty) return const SizedBox.shrink();
            final v = evaluateAmountExpression(value.text);
            return Padding(
              padding: const EdgeInsets.only(top: 6, left: 4),
              child: Text(
                formatCurrency(v),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            );
          },
        ),
      ],
    );
  }
}

/// Input nominal besar dengan dukungan tombol kalkulator mini (+, -, ×, ÷, =).
class BigAmountField extends StatefulWidget {
  const BigAmountField({
    super.key,
    required this.controller,
    this.hint = '0',
    this.showCalculatorBar = true,
    this.autofocus = false,
    this.onChanged,
  });
  final TextEditingController controller;
  final String hint;
  final bool showCalculatorBar;
  final bool autofocus;
  final ValueChanged<String>? onChanged;

  @override
  State<BigAmountField> createState() => _BigAmountFieldState();
}

class _BigAmountFieldState extends State<BigAmountField> {
  bool _hasOperator(String text) => RegExp(r'[+\-×÷*/]').hasMatch(text);

  void _appendOperator(String op) {
    HapticFeedback.selectionClick();
    final cur = widget.controller.text.trim();
    if (cur.isEmpty) return;
    if (RegExp(r'[+\-×÷*/]$').hasMatch(cur)) {
      widget.controller.text = '${cur.substring(0, cur.length - 1)}$op';
    } else {
      widget.controller.text = '$cur$op';
    }
    widget.controller.selection =
        TextSelection.collapsed(offset: widget.controller.text.length);
    widget.onChanged?.call(widget.controller.text);
  }

  void _applyEquals() {
    HapticFeedback.lightImpact();
    final res = evaluateAmountExpression(widget.controller.text);
    widget.controller.text = res > 0 ? formatRupiahNoSymbol(res) : '';
    widget.controller.selection =
        TextSelection.collapsed(offset: widget.controller.text.length);
    widget.onChanged?.call(widget.controller.text);
  }

  @override
  Widget build(BuildContext context) {
    final secondary = AppTheme.secondaryText(context);
    final subtle = AppTheme.subtleFill(context);

    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: widget.controller,
      builder: (context, value, _) {
        final exprMode = _hasOperator(value.text);
        final evaluated = evaluateAmountExpression(value.text);

        return Column(
          children: [
            TextField(
              controller: widget.controller,
              autofocus: widget.autofocus,
              onChanged: widget.onChanged,
              textAlign: TextAlign.center,
              style: AppTheme.moneyStyle(
                context,
                fontSize: 32,
                fontWeight: FontWeight.w800,
                letterSpacing: -1.0,
              ),
              keyboardType: TextInputType.number,
              inputFormatters: exprMode ? null : [ThousandsFormatter()],
              decoration: InputDecoration(
                hintText: widget.hint,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                hintStyle: TextStyle(color: secondary.withValues(alpha: 0.45)),
                prefixText: value.text.isEmpty || exprMode ? '' : 'Rp ',
                prefixStyle: AppTheme.moneyStyle(
                  context,
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: secondary,
                ),
              ),
            ),
            if (exprMode)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  '= ${formatCurrency(evaluated)}',
                  style: AppTheme.moneyStyle(
                    context,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.emerald,
                  ),
                ),
              ),
            if (widget.showCalculatorBar)
              Padding(
                padding: const EdgeInsets.only(top: 2, bottom: 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final op in const ['+', '-', '×', '÷'])
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: InkWell(
                          onTap: () => _appendOperator(op),
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            width: 38,
                            height: 32,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: subtle,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              op,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.primaryText(context),
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (exprMode)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: InkWell(
                          onTap: _applyEquals,
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            width: 44,
                            height: 32,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: AppTheme.emerald,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Text(
                              '=',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}
