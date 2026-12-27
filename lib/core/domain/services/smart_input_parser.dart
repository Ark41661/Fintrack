import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/models/enums.dart';
import 'package:fintrack/core/domain/services/category_intelligence_service.dart';

class ParsedQuickTransaction {
  const ParsedQuickTransaction({
    required this.amount,
    required this.type,
    required this.note,
    this.account,
    this.category,
    this.hasExplicitAccount = false,
  });

  final double amount;
  final String type;
  final String note;
  final Account? account;
  final Category? category;
  final bool hasExplicitAccount;
}

class SmartInputParser {
  SmartInputParser(this._catIntel);

  final CategoryIntelligenceService _catIntel;

  static const _incomeHints = [
    'gaji',
    'salary',
    'bonus',
    'thr',
    'dividen',
    'cuan',
    'profit',
    'honor',
    'freelance',
    'omzet',
    'omset',
    'cashback',
    'dikasih',
    'terima',
    'masuk',
    'piutang',
  ];

  static final _amountRegex = RegExp(
    r'(?:^|\s)([+-])?\s*(?:rp\.?\s*)?(\d+(?:[.,]\d+)?)\s*(jt|juta|m|rb|ribu|k)?(?=\s|$)',
    caseSensitive: false,
  );

  ParsedQuickTransaction? parse(
    String rawInput, {
    required List<Account> accounts,
    required List<Category> categories,
    Map<String, String> customKeywordRules = const {},
    List<Transaction> recentHistory = const [],
  }) {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) return null;

    double? amount;
    String? signPrefix;
    RegExpMatch? bestMatch;

    for (final match in _amountRegex.allMatches(trimmed)) {
      final sign = match.group(1);
      final numRaw = match.group(2);
      final suffix = (match.group(3) ?? '').toLowerCase();
      if (numRaw == null) continue;

      final parsedVal = _parseNumberWithSuffix(numRaw, suffix);
      if (parsedVal != null && parsedVal > 0) {
        // Prefer matches with explicit unit suffix or larger numeric value
        if (bestMatch == null || suffix.isNotEmpty || parsedVal > (amount ?? 0)) {
          amount = parsedVal;
          signPrefix = sign;
          bestMatch = match;
        }
      }
    }

    if (amount == null || amount <= 0 || bestMatch == null) return null;

    // Remove the matched amount token to inspect remaining words
    final withoutAmount =
        '${trimmed.substring(0, bestMatch.start)} ${trimmed.substring(bestMatch.end)}'
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();

    final lowerWithoutAmount = withoutAmount.toLowerCase();

    // Detect transaction type
    String txType = TransactionTypes.expense;
    if (signPrefix == '+') {
      txType = TransactionTypes.income;
    } else if (signPrefix == '-') {
      txType = TransactionTypes.expense;
    } else {
      for (final hint in _incomeHints) {
        if (lowerWithoutAmount.contains(hint)) {
          txType = TransactionTypes.income;
          break;
        }
      }
    }

    // Match account name fuzzy against active accounts (longest match first)
    final activeAccounts = accounts.where((a) => a.isActive).toList()
      ..sort((a, b) => b.name.length.compareTo(a.name.length));

    Account? matchedAccount;
    String cleanedNote = withoutAmount;

    for (final acc in activeAccounts) {
      final accLower = acc.name.trim().toLowerCase();
      if (accLower.length < 2) continue;
      final pattern = RegExp(
        '(?:^|\\s)(?:pakai\\s+|via\\s+|dari\\s+|ke\\s+)?${RegExp.escape(accLower)}(?=\\s|\$)',
        caseSensitive: false,
      );
      if (pattern.hasMatch(cleanedNote)) {
        matchedAccount = acc;
        cleanedNote = cleanedNote
            .replaceFirst(pattern, ' ')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();
        break;
      }
    }

    // Also try matching the first significant word of account name (e.g. "BCA" from "Bank BCA")
    if (matchedAccount == null) {
      for (final acc in activeAccounts) {
        final tokens = acc.name
            .toLowerCase()
            .split(RegExp(r'\s+'))
            .where((t) => t.length >= 3 && t != 'bank' && t != 'dompet' && t != 'rekening')
            .toList();
        for (final token in tokens) {
          final pattern = RegExp(
            '(?:^|\\s)(?:pakai\\s+|via\\s+|dari\\s+|ke\\s+)?${RegExp.escape(token)}(?=\\s|\$)',
            caseSensitive: false,
          );
          if (pattern.hasMatch(cleanedNote)) {
            matchedAccount = acc;
            cleanedNote = cleanedNote
                .replaceFirst(pattern, ' ')
                .replaceAll(RegExp(r'\s+'), ' ')
                .trim();
            break;
          }
        }
        if (matchedAccount != null) break;
      }
    }

    final hasExplicitAccount = matchedAccount != null;
    final resolvedAccount =
        matchedAccount ?? (activeAccounts.isNotEmpty ? activeAccounts.first : null);

    // Suggest category from note (custom rules -> dictionary -> past tx history)
    final suggestedCategory = _catIntel.suggestCategory(
      note: cleanedNote.isNotEmpty ? cleanedNote : withoutAmount,
      categories: categories,
      txType: txType,
      customRules: customKeywordRules,
      recentHistory: recentHistory,
    );

    final eligibleCats = categories
        .where((c) => !c.isArchived && c.type == txType)
        .toList();
    final fallbackCategory = eligibleCats
            .where((c) => c.name.toLowerCase().contains('lain'))
            .firstOrNull ??
        (eligibleCats.isNotEmpty ? eligibleCats.first : null);

    final finalCategory = suggestedCategory ?? fallbackCategory;
    final finalNote = cleanedNote.isNotEmpty
        ? _capitalizeFirst(cleanedNote)
        : (finalCategory?.name ?? 'Transaksi Cepat');

    return ParsedQuickTransaction(
      amount: amount,
      type: txType,
      note: finalNote,
      account: resolvedAccount,
      category: finalCategory,
      hasExplicitAccount: hasExplicitAccount,
    );
  }

  double? _parseNumberWithSuffix(String rawNum, String suffix) {
    final normalized = rawNum.trim();
    if (suffix == 'jt' || suffix == 'juta' || suffix == 'm') {
      final v = double.tryParse(normalized.replaceAll(',', '.'));
      return v == null ? null : v * 1000000;
    }
    if (suffix == 'rb' || suffix == 'ribu' || suffix == 'k') {
      final v = double.tryParse(normalized.replaceAll(',', '.'));
      return v == null ? null : v * 1000;
    }

    // No suffix: check if dot/comma is Indonesian thousands separator (e.g., 35.000)
    if (RegExp(r'^\d{1,3}(?:\.\d{3})+$').hasMatch(normalized)) {
      return double.tryParse(normalized.replaceAll('.', ''));
    }
    if (RegExp(r'^\d{1,3}(?:,\d{3})+$').hasMatch(normalized)) {
      return double.tryParse(normalized.replaceAll(',', ''));
    }
    final plain = double.tryParse(normalized.replaceAll(',', '.'));
    // Ignore tiny standalone integers like "1" or "2" unless >= 100 (e.g. "2 kopi 25rb")
    if (plain != null && plain < 100) return null;
    return plain;
  }

  String _capitalizeFirst(String s) {
    if (s.isEmpty) return s;
    return s[0].toUpperCase() + s.substring(1);
  }
}
