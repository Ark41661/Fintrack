import 'package:drift/drift.dart' show Value;
import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/models/enums.dart';
import 'package:fintrack/core/domain/services/category_intelligence_service.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/widgets/obsidian_widgets.dart';
import 'package:fintrack/core/widgets/summary_card.dart';
import 'package:fintrack/features/reports/widgets/category_deep_dive_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:uuid/uuid.dart';

class CategoriesScreen extends ConsumerStatefulWidget {
  const CategoriesScreen({super.key});

  @override
  ConsumerState<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends ConsumerState<CategoriesScreen> {
  String _selectedType = CategoryTypes.expense;

  @override
  Widget build(BuildContext context) {
    final allCatsAsync = ref.watch(allCategoriesProvider);
    final bucketOverrides = ref.watch(category503020TagsProvider).valueOrNull ?? {};
    final catIntel = ref.watch(categoryIntelligenceServiceProvider);
    final secondary = AppTheme.secondaryText(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Kelola Kategori'),
        actions: [
          IconButton(
            icon: const Icon(LucideIcons.plus, size: 21),
            tooltip: 'Tambah kategori',
            onPressed: () => _openCategoryModal(context),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
        children: [
          PillSegmentedBar<String>(
            items: const [
              (value: CategoryTypes.expense, label: 'Pengeluaran'),
              (value: CategoryTypes.income, label: 'Pemasukan'),
            ],
            selected: _selectedType,
            onSelect: (v) => setState(() => _selectedType = v),
          ),
          const SizedBox(height: 10),
          Text(
            'Ketuk kategori untuk melihat analisis bulanan. Edit untuk mengatur Emoji & rasio 50/30/20.',
            style: TextStyle(fontSize: 11, color: secondary),
          ),
          const SizedBox(height: 12),
          allCatsAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('Error: $e')),
            data: (cats) {
              final filtered = cats.where((c) => c.type == _selectedType).toList()
                ..sort((a, b) {
                  if (a.isArchived != b.isArchived) {
                    return a.isArchived ? 1 : -1;
                  }
                  return a.name.compareTo(b.name);
                });

              if (filtered.isEmpty) {
                return EmptyState(
                  message: 'Belum ada kategori di tipe ini.',
                  action: FilledButton.icon(
                    onPressed: () => _openCategoryModal(context),
                    icon: const Icon(LucideIcons.plus, size: 18),
                    label: const Text('Tambah Kategori'),
                  ),
                );
              }

              return ObsidianCard(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  children: [
                    for (var i = 0; i < filtered.length; i++) ...[
                      if (i > 0) const Divider(indent: 68),
                      _buildCategoryRow(
                        filtered[i],
                        filtered,
                        catIntel.resolveBucket(filtered[i], bucketOverrides),
                        secondary,
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openCategoryModal(context),
        backgroundColor: AppTheme.accentPrimary(context),
        foregroundColor: AppTheme.accentOnPrimary(context),
        icon: const Icon(LucideIcons.plus, size: 19),
        label: const Text('Kategori Baru', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
    );
  }

  Widget _buildCategoryRow(
    Category cat,
    List<Category> sameTypeCategories,
    BudgetBucket bucket,
    Color secondary,
  ) {
    final color = Color(cat.color);
    final isExpense = cat.type == CategoryTypes.expense;

    return ListTile(
      onTap: () => showCategoryDeepDiveSheet(context, ref, category: cat),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: color.withValues(alpha: cat.isArchived ? 0.08 : 0.16),
          borderRadius: BorderRadius.circular(13),
        ),
        child: Center(
          child: CategoryIconView(
            iconName: cat.icon,
            color: cat.isArchived ? secondary : color,
            size: 20,
          ),
        ),
      ),
      title: Row(
        children: [
          Flexible(
            child: Text(
              cat.name,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                decoration: cat.isArchived ? TextDecoration.lineThrough : null,
                color: cat.isArchived ? secondary : null,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (isExpense && !cat.isArchived) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: Color(bucket.colorHex).withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                bucket.shortLabel,
                style: TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  color: Color(bucket.colorHex),
                ),
              ),
            ),
          ],
        ],
      ),
      subtitle: Text(
        cat.isArchived
            ? 'Diarsipkan (tidak muncul di form)'
            : (cat.isDefault ? 'Kategori bawaan' : 'Kategori kustom'),
        style: TextStyle(fontSize: 11, color: secondary),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: const Icon(LucideIcons.pencil, size: 17),
            tooltip: 'Edit',
            onPressed: () => _openCategoryModal(context, existing: cat),
          ),
          if (!cat.isArchived)
            IconButton(
              icon: Icon(LucideIcons.split, size: 17, color: secondary),
              tooltip: 'Gabung ke kategori lain',
              onPressed: () => _openMergeDialog(cat, sameTypeCategories),
            ),
          IconButton(
            icon: Icon(
              cat.isArchived ? LucideIcons.circleCheck : LucideIcons.x,
              size: 17,
              color: cat.isArchived ? AppTheme.emerald : secondary,
            ),
            tooltip: cat.isArchived ? 'Aktifkan kembali' : 'Arsipkan',
            onPressed: () async {
              HapticFeedback.selectionClick();
              await ref
                  .read(databaseProvider)
                  .setCategoryArchived(cat.id, !cat.isArchived);
              invalidateFinancialData(ref);
            },
          ),
        ],
      ),
    );
  }

  Future<void> _openMergeDialog(Category source, List<Category> sameType) async {
    final targets =
        sameType.where((c) => !c.isArchived && c.id != source.id).toList();
    if (targets.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tidak ada kategori tujuan aktif lainnya')),
      );
      return;
    }

    var targetId = targets.first.id;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Gabungkan Kategori'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Seluruh transaksi & anggaran dari "${source.name}" akan dipindahkan ke kategori tujuan, lalu "${source.name}" diarsipkan dengan aman.',
                style: const TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                key: ValueKey('merge_target_$targetId'),
                initialValue: targetId,
                decoration: const InputDecoration(labelText: 'Kategori Tujuan'),
                items: targets
                    .map((c) => DropdownMenuItem(value: c.id, child: Text(c.name)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setDialogState(() => targetId = v);
                },
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Gabungkan'),
            ),
          ],
        ),
      ),
    );

    if (ok != true || !mounted) return;

    final moved = await ref
        .read(categoryIntelligenceServiceProvider)
        .mergeAndArchiveCategory(fromCategoryId: source.id, toCategoryId: targetId);
    HapticFeedback.mediumImpact();
    invalidateFinancialData(ref);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Berhasil menggabungkan ($moved transaksi dipindahkan)'),
        ),
      );
    }
  }

  Future<void> _openCategoryModal(BuildContext context, {Category? existing}) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    var selectedIcon = existing?.icon ?? 'shopping_bag';
    var selectedColor = existing?.color ?? kAccentColorPalette.first;
    var type = existing?.type ?? _selectedType;
    var useEmoji = isEmojiIcon(selectedIcon);

    final overrides = ref.read(category503020TagsProvider).valueOrNull ?? {};
    var selectedBucket = existing != null
        ? ref.read(categoryIntelligenceServiceProvider).resolveBucket(existing, overrides)
        : BudgetBucket.wants;

    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setModalState) => Container(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.88),
            decoration: BoxDecoration(
              color: AppTheme.surfaceCard(ctx),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            ),
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 16,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppTheme.secondaryText(ctx).withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: Color(selectedColor).withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Center(
                          child: CategoryIconView(
                            iconName: selectedIcon,
                            color: Color(selectedColor),
                            size: 20,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        existing == null ? 'Kategori Baru' : 'Edit Kategori',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (existing == null) ...[
                    PillSegmentedBar<String>(
                      items: const [
                        (value: CategoryTypes.expense, label: 'Pengeluaran'),
                        (value: CategoryTypes.income, label: 'Pemasukan'),
                      ],
                      selected: type,
                      onSelect: (v) => setModalState(() => type = v),
                    ),
                    const SizedBox(height: 14),
                  ],
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nama Kategori',
                      hintText: 'Contoh: Kopi, Gym, Langganan AI...',
                    ),
                    textCapitalization: TextCapitalization.words,
                  ),
                  if (type == CategoryTypes.expense) ...[
                    const SizedBox(height: 16),
                    const Text(
                      'Kelompok Rasio 50/30/20',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    PillSegmentedBar<BudgetBucket>(
                      items: const [
                        (value: BudgetBucket.needs, label: 'Kebutuhan'),
                        (value: BudgetBucket.wants, label: 'Keinginan'),
                        (value: BudgetBucket.savings, label: 'Tabungan'),
                      ],
                      selected: selectedBucket,
                      onSelect: (b) => setModalState(() => selectedBucket = b),
                    ),
                  ],
                  const SizedBox(height: 16),
                  const Text('Pilih Warna',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: kAccentColorPalette.map((c) {
                      final active = c == selectedColor;
                      return GestureDetector(
                        onTap: () => setModalState(() => selectedColor = c),
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: Color(c),
                            shape: BoxShape.circle,
                            border: active ? Border.all(color: Colors.white, width: 2.5) : null,
                            boxShadow: active
                                ? [BoxShadow(color: Color(c).withValues(alpha: 0.5), blurRadius: 8)]
                                : null,
                          ),
                          child: active
                              ? const Icon(LucideIcons.check, size: 15, color: Colors.white)
                              : null,
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      const Text('Pilih Ikon / Emoji',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                      const Spacer(),
                      ChoiceChip(
                        label: const Text('Ikon', style: TextStyle(fontSize: 11)),
                        selected: !useEmoji,
                        onSelected: (_) => setModalState(() => useEmoji = false),
                      ),
                      const SizedBox(width: 6),
                      ChoiceChip(
                        label: const Text('Emoji 😊', style: TextStyle(fontSize: 11)),
                        selected: useEmoji,
                        onSelected: (_) => setModalState(() => useEmoji = true),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (!useEmoji)
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: kCategoryIconNames.map((iconName) {
                        final active = iconName == selectedIcon;
                        return InkWell(
                          onTap: () => setModalState(() => selectedIcon = iconName),
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: active
                                  ? Color(selectedColor)
                                  : AppTheme.subtleFill(ctx),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              iconFromName(iconName),
                              size: 19,
                              color: active ? Colors.white : AppTheme.secondaryText(ctx),
                            ),
                          ),
                        );
                      }).toList(),
                    )
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: kCategoryEmojis.map((em) {
                        final encoded = encodeEmojiIcon(em);
                        final active = encoded == selectedIcon;
                        return InkWell(
                          onTap: () => setModalState(() => selectedIcon = encoded),
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            width: 42,
                            height: 42,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: active
                                  ? Color(selectedColor).withValues(alpha: 0.22)
                                  : AppTheme.subtleFill(ctx),
                              borderRadius: BorderRadius.circular(12),
                              border: active
                                  ? Border.all(color: Color(selectedColor), width: 1.5)
                                  : null,
                            ),
                            child: Text(em, style: const TextStyle(fontSize: 20)),
                          ),
                        );
                      }).toList(),
                    ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () async {
                        final name = nameCtrl.text.trim();
                        if (name.isEmpty) return;
                        final db = ref.read(databaseProvider);
                        final String savedId;
                        if (existing == null) {
                          savedId = const Uuid().v4();
                          await db.insertCategory(CategoriesCompanion.insert(
                            id: savedId,
                            name: name,
                            type: type,
                            icon: Value(selectedIcon),
                            color: Value(selectedColor),
                            isDefault: const Value(false),
                          ));
                        } else {
                          savedId = existing.id;
                          await db.updateCategory(existing.copyWith(
                            name: name,
                            icon: selectedIcon,
                            color: selectedColor,
                          ));
                        }
                        if (type == CategoryTypes.expense) {
                          await ref
                              .read(categoryIntelligenceServiceProvider)
                              .setCategoryBucket(savedId, selectedBucket);
                        }
                        HapticFeedback.mediumImpact();
                        invalidateFinancialData(ref);
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                      child: Text(existing == null ? 'Simpan Kategori' : 'Perbarui Kategori'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    } finally {
      nameCtrl.dispose();
    }
  }
}
