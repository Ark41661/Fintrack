import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:flutter/material.dart';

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
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Colors.grey.shade600,
                        ),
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
    this.icon = Icons.inbox_outlined,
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
            Icon(icon, size: 64, color: Colors.grey.shade400),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade600),
            ),
            if (action != null) ...[const SizedBox(height: 16), action!],
          ],
        ),
      ),
    );
  }
}

IconData iconFromName(String name) {
  return switch (name) {
    'restaurant' => Icons.restaurant,
    'directions_car' => Icons.directions_car,
    'shopping_bag' => Icons.shopping_bag,
    'receipt_long' => Icons.receipt_long,
    'school' => Icons.school,
    'local_hospital' => Icons.local_hospital,
    'movie' => Icons.movie,
    'home' => Icons.home,
    'credit_card' => Icons.credit_card,
    'account_balance' => Icons.account_balance,
    'favorite' => Icons.favorite,
    'payments' => Icons.payments,
    'tune' => Icons.tune,
    'work' => Icons.work,
    'card_giftcard' => Icons.card_giftcard,
    'laptop' => Icons.laptop,
    'trending_up' => Icons.trending_up,
    'redeem' => Icons.redeem,
    'sell' => Icons.sell,
    _ => Icons.category,
  };
}

Color colorFromInt(int value) => Color(value);
