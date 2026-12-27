import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/models/enums.dart';

enum BudgetBucket {
  needs,
  wants,
  savings;

  String get code => name;

  String get label => switch (this) {
        BudgetBucket.needs => 'Kebutuhan (50%)',
        BudgetBucket.wants => 'Keinginan (30%)',
        BudgetBucket.savings => 'Tabungan & Aset (20%)',
      };

  String get shortLabel => switch (this) {
        BudgetBucket.needs => 'Kebutuhan',
        BudgetBucket.wants => 'Keinginan',
        BudgetBucket.savings => 'Tabungan',
      };

  int get idealPct => switch (this) {
        BudgetBucket.needs => 50,
        BudgetBucket.wants => 30,
        BudgetBucket.savings => 20,
      };

  int get colorHex => switch (this) {
        BudgetBucket.needs => 0xFF0284C7, // Sky
        BudgetBucket.wants => 0xFFD97706, // Amber
        BudgetBucket.savings => 0xFF059669, // Emerald
      };

  static BudgetBucket? fromCode(String? raw) => switch (raw) {
        'needs' => BudgetBucket.needs,
        'wants' => BudgetBucket.wants,
        'savings' => BudgetBucket.savings,
        _ => null,
      };
}

class Rule503020Summary {
  const Rule503020Summary({
    required this.needsAmount,
    required this.wantsAmount,
    required this.savingsAmount,
    required this.totalIncome,
    required this.totalExpense,
    required this.needsPct,
    required this.wantsPct,
    required this.savingsPct,
    required this.basisIsIncome,
  });

  final double needsAmount;
  final double wantsAmount;
  final double savingsAmount;
  final double totalIncome;
  final double totalExpense;
  final double needsPct;
  final double wantsPct;
  final double savingsPct;
  final bool basisIsIncome;

  bool get hasData => totalExpense > 0 || totalIncome > 0;
}

class CategoryIntelligenceService {
  CategoryIntelligenceService(this._db);

  final AppDatabase _db;

  static const _tagsSettingKey = 'category_503020_tags';
  static const _keywordRulesSettingKey = 'category_keyword_rules';

  static const _stopWords = <String>{
    'beli',
    'bayar',
    'buat',
    'untuk',
    'sama',
    'dengan',
    'dari',
    'yang',
    'tadi',
    'pagi',
    'siang',
    'sore',
    'malam',
    'hari',
    'ini',
    'kemarin',
    'pakai',
    'pake',
    'via',
    'dan',
    'di',
    'ke',
    'rp',
    'idr',
    'nya',
  };

  // --- 50/30/20 Tagging ---

  static BudgetBucket defaultBucketForName(String categoryName) {
    final lower = categoryName.toLowerCase();
    if (_containsAny(lower, const [
      'tabung',
      'invest',
      'darurat',
      'saham',
      'reksadana',
      'emas',
      'saving',
      'zakat',
      'sedekah',
      'donasi',
    ])) {
      return BudgetBucket.savings;
    }
    if (_containsAny(lower, const [
      'makan',
      'minum',
      'transport',
      'tagihan',
      'utilitas',
      'kesehatan',
      'pendidikan',
      'rumah',
      'kos',
      'sewa',
      'listrik',
      'air',
      'internet',
      'cicilan',
      'utang',
      'pajak',
      'keluarga',
      'grocer',
      'bensin',
    ])) {
      return BudgetBucket.needs;
    }
    return BudgetBucket.wants;
  }

  Future<Map<String, BudgetBucket>> getBucketOverrides() async {
    final raw = await _db.getSetting(_tagsSettingKey);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final result = <String, BudgetBucket>{};
      for (final entry in decoded.entries) {
        final b = BudgetBucket.fromCode(entry.value as String?);
        if (b != null) result[entry.key] = b;
      }
      return result;
    } catch (_) {
      return {};
    }
  }

  Future<void> setCategoryBucket(String categoryId, BudgetBucket bucket) async {
    final map = await getBucketOverrides();
    map[categoryId] = bucket;
    final encoded = jsonEncode({for (final e in map.entries) e.key: e.value.code});
    await _db.setSetting(_tagsSettingKey, encoded);
  }

  BudgetBucket resolveBucket(
    Category? category,
    Map<String, BudgetBucket> overrides,
  ) {
    if (category == null) return BudgetBucket.wants;
    return overrides[category.id] ?? defaultBucketForName(category.name);
  }

  Rule503020Summary calculate503020({
    required List<Transaction> transactions,
    required List<Category> categories,
    required Map<String, BudgetBucket> overrides,
  }) {
    final catsById = {for (final c in categories) c.id: c};
    double totalIncome = 0;
    double needs = 0;
    double wants = 0;
    double explicitSavings = 0;
    double totalExpense = 0;

    for (final tx in transactions) {
      if (tx.type == TransactionTypes.income) {
        totalIncome += tx.amount;
      } else if (tx.type == TransactionTypes.adjustment && tx.amount > 0) {
        totalIncome += tx.amount;
      } else if (tx.type == TransactionTypes.expense) {
        totalExpense += tx.amount;
        final bucket = resolveBucket(catsById[tx.categoryId], overrides);
        switch (bucket) {
          case BudgetBucket.needs:
            needs += tx.amount;
          case BudgetBucket.wants:
            wants += tx.amount;
          case BudgetBucket.savings:
            explicitSavings += tx.amount;
        }
      } else if (tx.type == TransactionTypes.transfer && tx.feeAmount > 0) {
        totalExpense += tx.feeAmount;
        needs += tx.feeAmount;
      }
    }

    final basisIsIncome = totalIncome > 0;
    final netCashSaved =
        basisIsIncome ? (totalIncome - totalExpense).clamp(0.0, double.infinity).toDouble() : 0.0;
    final savingsTotal = explicitSavings + netCashSaved;

    if (basisIsIncome) {
      return Rule503020Summary(
        needsAmount: needs,
        wantsAmount: wants,
        savingsAmount: savingsTotal,
        totalIncome: totalIncome,
        totalExpense: totalExpense,
        needsPct: (needs / totalIncome * 100),
        wantsPct: (wants / totalIncome * 100),
        savingsPct: (savingsTotal / totalIncome * 100),
        basisIsIncome: true,
      );
    }

    final denom = totalExpense > 0 ? totalExpense : 1.0;
    return Rule503020Summary(
      needsAmount: needs,
      wantsAmount: wants,
      savingsAmount: explicitSavings,
      totalIncome: 0,
      totalExpense: totalExpense,
      needsPct: totalExpense > 0 ? (needs / denom * 100) : 0,
      wantsPct: totalExpense > 0 ? (wants / denom * 100) : 0,
      savingsPct: totalExpense > 0 ? (explicitSavings / denom * 100) : 0,
      basisIsIncome: false,
    );
  }

  // --- Offline Smart Auto-Categorization (180+ Indonesian Keywords + Auto-Learn) ---

  static const Map<String, List<String>> _expenseKeywordGroups = {
    'makan': [
      // Makanan berat & kuliner Indonesia
      'makan',
      'maksi',
      'makmal',
      'sarapan',
      'lunch',
      'dinner',
      'brunch',
      'nasi',
      'nasgor',
      'nasi goreng',
      'nasi uduk',
      'nasi kuning',
      'nasi padang',
      'ayam',
      'geprek',
      'penyet',
      'pecel',
      'lele',
      'bebek',
      'ikan',
      'seafood',
      'bakso',
      'mie',
      'mi ayam',
      'mie ayam',
      'bakmi',
      'kwetiau',
      'bihun',
      'indomie',
      'warmindo',
      'burjo',
      'soto',
      'sop',
      'rawon',
      'rendang',
      'gulai',
      'sate',
      'tongseng',
      'tengkleng',
      'warteg',
      'padang',
      'gado',
      'ketoprak',
      'karedok',
      'lotek',
      'lontong',
      'bubur',
      'gudeg',
      'pempek',
      'tekwan',
      'coto',
      'konro',
      'seblak',
      'catering',
      'katering',
      'lauk',
      'angkringan',
      'warkop',
      'warung',
      'resto',
      'restoran',
      'cafe',
      'kafe',
      'bistro',
      // Fast food, street food & jajanan
      'kebab',
      'shawarma',
      'burger',
      'pizza',
      'pasta',
      'spaghetti',
      'steak',
      'sushi',
      'ramen',
      'udon',
      'dimsum',
      'gyoza',
      'takoyaki',
      'corndog',
      'topokki',
      'tteokbokki',
      'martabak',
      'terang bulan',
      'gorengan',
      'tahu',
      'tempe',
      'cilok',
      'cimol',
      'cireng',
      'siomay',
      'batagor',
      'pentol',
      'risol',
      'pastel',
      'lemper',
      'pempek',
      'jajan',
      'jajanan',
      'cemilan',
      'camilan',
      'snack',
      'keripik',
      'roti',
      'donat',
      'kue',
      'cake',
      'bakery',
      'pastry',
      'croissant',
      'pisang',
      'coklat',
      'permen',
      'buah',
      'salad',
      'sayur',
      // Minuman & kedai kopi
      'minum',
      'kopi',
      'ngopi',
      'coffee',
      'latte',
      'americano',
      'espresso',
      'cappuccino',
      'matcha',
      'teh',
      'es teh',
      'teh tarik',
      'boba',
      'jus',
      'juice',
      'smoothie',
      'susu',
      'yogurt',
      'es krim',
      'ice cream',
      'gelato',
      'es campur',
      'es teler',
      'es kelapa',
      'es jeruk',
      'air mineral',
      // Brand F&B & food delivery populer Indonesia
      'starbucks',
      'fore',
      'kenangan',
      'janji jiwa',
      'tomoro',
      'point coffee',
      'tuku',
      'chatime',
      'haus',
      'mixue',
      'momoyo',
      'kfc',
      'mcd',
      'mcdonald',
      'burger king',
      'wendy',
      'richeese',
      'hokben',
      'marugame',
      'solaria',
      'yoshinoya',
      'subway',
      'domino',
      'phd',
      'pizza hut',
      'jco',
      'dunkin',
      'breadtalk',
      'holland bakery',
      'gofood',
      'grabfood',
      'shopeefood',
      'foodcourt',
      'kantin',
    ],
    'transport': [
      'bensin',
      'bbm',
      'pertalite',
      'pertamax',
      'pertamina',
      'solar',
      'dexlite',
      'spbu',
      'shell',
      'vivo',
      'bp akr',
      'gojek',
      'goride',
      'gocar',
      'grab',
      'grabbike',
      'grabcar',
      'maxim',
      'indrive',
      'ojek',
      'ojol',
      'taksi',
      'taxi',
      'bluebird',
      'parkir',
      'parkiran',
      'valet',
      'tol',
      'etoll',
      'e-toll',
      'flazz',
      'brizzi',
      'emoney',
      'e-money',
      'tapcash',
      'kereta',
      'kai',
      'krl',
      'commuter',
      'mrt',
      'lrt',
      'whoosh',
      'transjakarta',
      'jaklingko',
      'angkot',
      'bus',
      'busway',
      'travel',
      'shuttle',
      'tiket pesawat',
      'pesawat',
      'garuda',
      'lion air',
      'citilink',
      'airasia',
      'pelita',
      'kapal',
      'ferry',
      'service motor',
      'servis',
      'bengkel',
      'oli',
      'ganti oli',
      'tambal',
      'ban',
      'aki',
      'cuci motor',
      'cuci mobil',
      'steam motor',
      'steam mobil',
    ],
    'tagihan': [
      'listrik',
      'pln',
      'token',
      'air',
      'pdam',
      'wifi',
      'wi-fi',
      'internet',
      'indihome',
      'biznet',
      'myrepublic',
      'firstmedia',
      'iconnet',
      'starlink',
      'pulsa',
      'kuota',
      'paket data',
      'telkomsel',
      'indosat',
      'im3',
      'tri',
      'xl',
      'axis',
      'smartfren',
      'byu',
      'kos',
      'kost',
      'kontrakan',
      'sewa',
      'ipl',
      'iuran',
      'keamanan',
      'sampah',
      'bpjs',
      'pajak',
      'pbb',
      'stnk',
      'sim',
      'cicilan',
      'kpr',
      'kartu kredit',
      'paylater',
      'tagihan',
      'asuransi',
      'admin bank',
    ],
    'belanja': [
      'indomaret',
      'alfamart',
      'alfamidi',
      'lawson',
      'familymart',
      'circle k',
      'superindo',
      'hypermart',
      'transmart',
      'lottemart',
      'ranch market',
      'hero',
      'grand lucky',
      'minimarket',
      'supermarket',
      'pasar',
      'shopee',
      'tokopedia',
      'tokped',
      'lazada',
      'blibli',
      'tiktok shop',
      'baju',
      'kaos',
      'kemeja',
      'celana',
      'jaket',
      'sepatu',
      'sandal',
      'tas',
      'dompet',
      'jam tangan',
      'kacamata',
      'skincare',
      'kosmetik',
      'makeup',
      'parfum',
      'sabun',
      'shampoo',
      'odol',
      'sikat gigi',
      'deterjen',
      'pewangi',
      'tisu',
      'belanja',
      'mall',
      'uniqlo',
      'h&m',
      'zara',
      'miniso',
      'mr diy',
      'ace hardware',
      'ikea',
      'informa',
      'laundry',
      'setrika',
      'galon',
      'aqua',
      'le minerale',
      'gas',
      'lpg',
      'elpiji',
      'beras',
      'telur',
      'minyak goreng',
      'gula',
      'barbershop',
      'cukur',
      'potong rambut',
      'salon',
    ],
    'kesehatan': [
      'dokter',
      'obat',
      'apotek',
      'apotik',
      'kimia farma',
      'k24',
      'century',
      'guardian',
      'watsons',
      'halodoc',
      'alodokter',
      'rumah sakit',
      'rs ',
      'puskesmas',
      'klinik',
      'lab',
      'medical',
      'checkup',
      'vitamin',
      'suplemen',
      'gigi',
      'dentist',
      'behel',
      'terapi',
      'pijat',
      'refleksi',
      'massage',
      'gym',
      'fitness',
      'olahraga',
      'badminton',
      'futsal',
      'minisoccer',
      'padel',
      'tenis',
      'renang',
      'lari',
    ],
    'hiburan': [
      'netflix',
      'spotify',
      'youtube',
      'disney',
      'vidio',
      'viu',
      'wetv',
      'hbo',
      'apple music',
      'icloud',
      'chatgpt',
      'gemini',
      'claude',
      'canva',
      'bioskop',
      'xxi',
      'cgv',
      'cinepolis',
      'nonton',
      'film',
      'game',
      'steam',
      'playstation',
      'nintendo',
      'xbox',
      'topup',
      'valorant',
      'mlbb',
      'mobile legends',
      'pubg',
      'genshin',
      'roblox',
      'billiard',
      'bowling',
      'karaoke',
      'konser',
      'event',
      'tiket',
      'liburan',
      'staycation',
      'hotel',
      'villa',
      'airbnb',
      'traveloka',
      'tiket.com',
      'agoda',
      'jalan-jalan',
      'nongkrong',
      'main',
    ],
    'pendidikan': [
      'buku',
      'novel',
      'komik',
      'gramedia',
      'kursus',
      'udemy',
      'coursera',
      'kuliah',
      'spp',
      'ukt',
      'sekolah',
      'les',
      'bimbel',
      'seminar',
      'workshop',
      'bootcamp',
      'sertifikasi',
      'print',
      'fotokopi',
      'fotocopy',
      'jilid',
      'alat tulis',
      'atk',
      'pulpen',
      'kertas',
    ],
    'hadiah': [
      'kado',
      'hadiah',
      'gift',
      'hampers',
      'parcel',
      'bunga',
      'buket',
      'kondangan',
      'amplop',
      'sumbangan',
      'sedekah',
      'infaq',
      'infak',
      'zakat',
      'donasi',
      'amal',
      'wakaf',
      'traktir',
      'nraktir',
      'patungan',
    ],
  };

  static const Map<String, List<String>> _incomeKeywordGroups = {
    'gaji': ['gaji', 'salary', 'payroll', 'upah', 'honor', 'bulanan', 'lembur'],
    'bonus': ['bonus', 'thr', 'insentif', 'komisi', 'reward', 'cashback', 'reimburse', 'klaim'],
    'freelance': ['freelance', 'proyek', 'project', 'klien', 'client', 'jasa', 'side job', 'fee'],
    'investasi': [
      'dividen',
      'bunga',
      'kupon',
      'profit',
      'cuan',
      'saham',
      'reksadana',
      'deposito',
      'obligasi',
      'sbn',
      'emas',
    ],
    'hadiah': ['hadiah', 'angpao', 'dikasih', 'kiriman', 'uang saku', 'ortu', 'orang tua', 'transferan'],
    'penjualan': ['jual', 'jualan', 'omzet', 'omset', 'dagang', 'toko', 'orderan', 'pembeli'],
  };

  Future<Map<String, String>> getCustomKeywordRules() async {
    final raw = await _db.getSetting(_keywordRulesSettingKey);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map((k, v) => MapEntry(k.toLowerCase(), v.toString()));
    } catch (_) {
      return {};
    }
  }

  Future<void> saveCustomKeywordRule(String keyword, String categoryId) async {
    final trimmed = keyword.trim().toLowerCase();
    if (trimmed.length < 2) return;
    final map = await getCustomKeywordRules();
    map[trimmed] = categoryId;
    await _db.setSetting(_keywordRulesSettingKey, jsonEncode(map));
  }

  /// Auto-learn meaningful phrase & primary tokens from user's note and chosen category.
  Future<void> learnFromNote({
    required String note,
    required String categoryId,
  }) async {
    final tokens = extractMeaningfulTokens(note);
    if (tokens.isEmpty) return;

    final map = await getCustomKeywordRules();
    // Learn full normalized phrase (up to 3 words) and primary token
    final phrase = tokens.take(3).join(' ');
    if (phrase.length >= 3) {
      map[phrase] = categoryId;
    }
    final first = tokens.first;
    if (first.length >= 3) {
      map[first] = categoryId;
    }
    await _db.setSetting(_keywordRulesSettingKey, jsonEncode(map));
  }

  Future<void> removeCustomKeywordRule(String keyword) async {
    final map = await getCustomKeywordRules();
    map.remove(keyword.trim().toLowerCase());
    await _db.setSetting(_keywordRulesSettingKey, jsonEncode(map));
  }

  static List<String> extractMeaningfulTokens(String raw) {
    final cleaned = raw
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s-]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (cleaned.isEmpty) return [];
    return cleaned
        .split(' ')
        .where((w) => w.length >= 2 && !RegExp(r'^\d+$').hasMatch(w) && !_stopWords.contains(w))
        .toList();
  }

  Category? suggestCategory({
    required String note,
    required List<Category> categories,
    required String txType,
    Map<String, String> customRules = const {},
    List<Transaction> recentHistory = const [],
  }) {
    final text = note.trim().toLowerCase();
    if (text.length < 2) return null;

    final eligible = categories
        .where((c) => !c.isArchived && c.type == txType)
        .toList();
    if (eligible.isEmpty) return null;

    final eligibleById = {for (final c in eligible) c.id: c};

    // 1. User-defined / Auto-learned rules (longest keyword match first)
    if (customRules.isNotEmpty) {
      final sortedRules = customRules.entries.toList()
        ..sort((a, b) => b.key.length.compareTo(a.key.length));
      for (final entry in sortedRules) {
        if (entry.key.length >= 2 && text.contains(entry.key)) {
          final match = eligibleById[entry.value];
          if (match != null) return match;
        }
      }
    }

    // 2. Direct category name match (e.g. user has custom category "Kopi" or "Kebab")
    for (final c in eligible) {
      final cLower = c.name.toLowerCase();
      if (cLower.length >= 3 && text.contains(cLower)) {
        return c;
      }
    }

    // 3. Built-in rich Indonesian keyword groups
    final groups = txType == TransactionTypes.income
        ? _incomeKeywordGroups
        : _expenseKeywordGroups;

    for (final entry in groups.entries) {
      final groupHint = entry.key;
      final keywords = entry.value;
      if (_containsAny(text, keywords)) {
        final match = eligible
            .where((c) => c.name.toLowerCase().contains(groupHint))
            .firstOrNull;
        if (match != null) return match;
      }
    }

    // 4. Historical Memory: learn from user's own past transactions offline
    if (recentHistory.isNotEmpty) {
      final inputTokens = extractMeaningfulTokens(text);
      if (inputTokens.isNotEmpty) {
        final scoreByCatId = <String, int>{};
        for (final tx in recentHistory) {
          if (tx.type != txType || tx.categoryId == null) continue;
          if (!eligibleById.containsKey(tx.categoryId)) continue;
          final txNote = tx.note.toLowerCase();
          if (txNote.isEmpty) continue;
          for (final tok in inputTokens) {
            if (tok.length >= 3 && txNote.contains(tok)) {
              scoreByCatId[tx.categoryId!] = (scoreByCatId[tx.categoryId!] ?? 0) + 1;
            }
          }
        }
        if (scoreByCatId.isNotEmpty) {
          final best = scoreByCatId.entries.reduce((a, b) => a.value >= b.value ? a : b);
          return eligibleById[best.key];
        }
      }
    }

    return null;
  }

  // --- Safe Merge Category ---

  Future<int> mergeAndArchiveCategory({
    required String fromCategoryId,
    required String toCategoryId,
  }) async {
    if (fromCategoryId == toCategoryId) {
      throw Exception('Kategori sumber dan tujuan tidak boleh sama.');
    }
    var movedTxCount = 0;
    await _db.transaction(() async {
      movedTxCount = await (_db.update(_db.transactions)
            ..where((t) => t.categoryId.equals(fromCategoryId)))
          .write(TransactionsCompanion(categoryId: Value(toCategoryId)));

      await (_db.update(_db.quickTemplates)
            ..where((t) => t.categoryId.equals(fromCategoryId)))
          .write(QuickTemplatesCompanion(categoryId: Value(toCategoryId)));

      await (_db.update(_db.recurringTransactions)
            ..where((t) => t.categoryId.equals(fromCategoryId)))
          .write(RecurringTransactionsCompanion(categoryId: Value(toCategoryId)));

      // Handle budgets carefully (unique on categoryId + month + year)
      final fromBudgets = await (_db.select(_db.budgets)
            ..where((b) => b.categoryId.equals(fromCategoryId)))
          .get();
      for (final fb in fromBudgets) {
        final existingTarget = await (_db.select(_db.budgets)
              ..where((b) =>
                  b.categoryId.equals(toCategoryId) &
                  b.month.equals(fb.month) &
                  b.year.equals(fb.year)))
            .getSingleOrNull();
        if (existingTarget != null) {
          await (_db.update(_db.budgets)..where((b) => b.id.equals(existingTarget.id)))
              .write(BudgetsCompanion(amount: Value(existingTarget.amount + fb.amount)));
          await _db.deleteBudget(fb.id);
        } else {
          await (_db.update(_db.budgets)..where((b) => b.id.equals(fb.id)))
              .write(BudgetsCompanion(categoryId: Value(toCategoryId)));
        }
      }

      await _db.setCategoryArchived(fromCategoryId, true);
    });
    return movedTxCount;
  }

  static bool _containsAny(String text, List<String> terms) {
    for (final term in terms) {
      if (text.contains(term)) return true;
    }
    return false;
  }
}
