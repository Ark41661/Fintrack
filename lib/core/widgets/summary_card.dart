import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class SummaryCard extends StatelessWidget {
  const SummaryCard({
    super.key,
    required this.title,
    required this.amount,
    this.color,
    this.subtitle,
    this.icon,
  });

  final String title;
  final double amount;
  final Color? color;
  final String? subtitle;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 18, color: color ?? Colors.grey),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              formatCurrency(amount),
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              Text(subtitle!, style: Theme.of(context).textTheme.bodySmall),
            ],
          ],
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.message,
    this.icon = LucideIcons.inbox,
    this.action,
  });

  final String message;
  final IconData icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: Colors.grey.shade400),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            if (action != null) ...[const SizedBox(height: 16), action!],
          ],
        ),
      ),
    );
  }
}

const kCategoryIconNames = [
  'restaurant',
  'directions_car',
  'shopping_bag',
  'receipt_long',
  'school',
  'local_hospital',
  'movie',
  'home',
  'credit_card',
  'account_balance',
  'favorite',
  'payments',
  'tune',
  'work',
  'card_giftcard',
  'laptop',
  'trending_up',
  'redeem',
  'sell',
  'flight',
  'coffee',
  'fitness_center',
  'pets',
  'savings',
  'bolt',
  'more_horiz',
];

const kCategoryEmojis = [
  '🍜',
  '☕',
  '🚗',
  '⛽',
  '🛍️',
  '🧾',
  '🏠',
  '💊',
  '🎓',
  '🎬',
  '✈️',
  '💼',
  '🎁',
  '💻',
  '📈',
  '🏋️',
  '🐾',
  '⚡',
  '🏦',
  '💳',
  '❤️',
  '🎯',
  '🛡️',
  '💰',
];

const kAccentColorPalette = [
  0xFF059669,
  0xFF0284C7,
  0xFF4F46E5,
  0xFFD97706,
  0xFFE11D48,
  0xFF7C3AED,
  0xFF0D9488,
  0xFF0F172A,
  0xFFEA580C,
  0xFFDB2777,
];

const kEmojiPrefix = 'emoji:';

bool isEmojiIcon(String name) =>
    name.startsWith(kEmojiPrefix) && name.length > kEmojiPrefix.length;

String extractEmoji(String name) =>
    isEmojiIcon(name) ? name.substring(kEmojiPrefix.length) : '';

String encodeEmojiIcon(String emoji) => '$kEmojiPrefix$emoji';

IconData iconFromName(String name) {
  return switch (name) {
    'restaurant' => LucideIcons.utensils,
    'directions_car' => LucideIcons.car,
    'shopping_bag' => LucideIcons.shoppingBag,
    'receipt_long' => LucideIcons.receiptText,
    'school' => LucideIcons.graduationCap,
    'local_hospital' => LucideIcons.heartPulse,
    'movie' => LucideIcons.clapperboard,
    'home' => LucideIcons.house,
    'credit_card' => LucideIcons.creditCard,
    'account_balance' => LucideIcons.landmark,
    'favorite' => LucideIcons.heart,
    'payments' => LucideIcons.banknote,
    'tune' => LucideIcons.slidersHorizontal,
    'work' => LucideIcons.briefcase,
    'card_giftcard' => LucideIcons.gift,
    'laptop' => LucideIcons.laptop,
    'trending_up' => LucideIcons.trendingUp,
    'redeem' => LucideIcons.award,
    'sell' => LucideIcons.tag,
    'flight' => LucideIcons.plane,
    'coffee' => LucideIcons.coffee,
    'fitness_center' => LucideIcons.dumbbell,
    'pets' => LucideIcons.pawPrint,
    'savings' => LucideIcons.piggyBank,
    'bolt' => LucideIcons.zap,
    'more_horiz' => LucideIcons.ellipsis,
    _ => LucideIcons.shapes,
  };
}

class CategoryIconView extends StatelessWidget {
  const CategoryIconView({
    super.key,
    required this.iconName,
    required this.color,
    this.size = 20,
  });

  final String iconName;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (isEmojiIcon(iconName)) {
      return Text(
        extractEmoji(iconName),
        style: TextStyle(fontSize: size * 0.95, height: 1.0),
      );
    }
    return Icon(iconFromName(iconName), size: size, color: color);
  }
}

Color colorFromInt(int value) => Color(value);
