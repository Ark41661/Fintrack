import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class ThousandsFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return const TextEditingValue(text: '');
    // avoid leading zeros: parse then format
    final n = int.tryParse(digits) ?? 0;
    final formatted = formatRupiahNoSymbol(n.toDouble());
    // keep cursor at end (native keyboard UX)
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
    // Ensure initial value is formatted if digits
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(
        controller: controller,
        decoration: InputDecoration(
          labelText: label,
          prefixText: 'Rp ',
          hintText: '0',
        ),
        keyboardType: TextInputType.number,
        inputFormatters: [ThousandsFormatter()],
      ),
      if (controller.text.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Builder(builder: (context) {
            final v = double.tryParse(controller.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
            return Text(formatCurrency(v), style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.grey[700]));
          }),
        ),
    ]);
  }
}

// Helper for modals: big centered amount
class BigAmountField extends StatefulWidget {
  const BigAmountField({super.key, required this.controller, this.hint = '0'});
  final TextEditingController controller;
  final String hint;
  @override
  State<BigAmountField> createState() => _BigAmountFieldState();
}

class _BigAmountFieldState extends State<BigAmountField> {
  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: widget.controller,
      autofocus: true,
      textAlign: TextAlign.center,
      style: const TextStyle(fontFamily: 'monospace', fontSize: 28, fontWeight: FontWeight.w900),
      keyboardType: TextInputType.number,
      inputFormatters: [ThousandsFormatter()],
      decoration: InputDecoration(
        hintText: widget.hint,
        border: InputBorder.none,
        hintStyle: const TextStyle(color: Color(0xFFCBD5E1)),
        prefixText: widget.controller.text.isEmpty ? '' : 'Rp ',
        prefixStyle: const TextStyle(fontFamily: 'monospace', fontSize: 28, fontWeight: FontWeight.w900),
      ),
      onChanged: (_) => setState(() {}),
    );
  }
}
