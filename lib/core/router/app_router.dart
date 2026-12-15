import 'package:fintrack/features/accounts/screens/account_detail_screen.dart';
import 'package:fintrack/features/accounts/screens/accounts_screen.dart';
import 'package:fintrack/features/budgets/screens/budgets_screen.dart';
import 'package:fintrack/features/dashboard/screens/dashboard_screen.dart';
import 'package:fintrack/features/plans/screens/plan_detail_screen.dart';
import 'package:fintrack/features/plans/screens/plan_form_screen.dart';
import 'package:fintrack/features/plans/screens/plans_screen.dart';
import 'package:fintrack/features/recurring/screens/recurring_form_screen.dart';
import 'package:fintrack/features/recurring/screens/recurring_list_screen.dart';
import 'package:fintrack/features/reports/screens/reports_screen.dart';
import 'package:fintrack/features/settings/screens/settings_screen.dart';
import 'package:fintrack/features/shell/main_shell.dart';
import 'package:fintrack/features/transactions/screens/transaction_form_screen.dart';
import 'package:fintrack/features/transactions/screens/transactions_screen.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>();
final _shellNavigatorKey = GlobalKey<NavigatorState>();

final appRouter = GoRouter(
  navigatorKey: _rootNavigatorKey,
  initialLocation: '/',
  routes: [
    ShellRoute(
      navigatorKey: _shellNavigatorKey,
      builder: (context, state, child) => MainShell(child: child),
      routes: [
        GoRoute(
          path: '/',
          pageBuilder: (context, state) =>
              const NoTransitionPage(child: DashboardScreen()),
        ),
        GoRoute(
          path: '/transactions',
          pageBuilder: (context, state) =>
              const NoTransitionPage(child: TransactionsScreen()),
        ),
        GoRoute(
          path: '/plans',
          pageBuilder: (context, state) =>
              const NoTransitionPage(child: PlansScreen()),
        ),
        GoRoute(
          path: '/reports',
          pageBuilder: (context, state) =>
              const NoTransitionPage(child: ReportsScreen()),
        ),
        GoRoute(
          path: '/settings',
          pageBuilder: (context, state) =>
              const NoTransitionPage(child: SettingsScreen()),
        ),
      ],
    ),
    GoRoute(
      parentNavigatorKey: _rootNavigatorKey,
      path: '/accounts',
      builder: (context, state) => const AccountsScreen(),
    ),
    GoRoute(
      parentNavigatorKey: _rootNavigatorKey,
      path: '/accounts/new',
      builder: (context, state) => const AccountFormScreen(),
    ),
    GoRoute(
      parentNavigatorKey: _rootNavigatorKey,
      path: '/accounts/:id',
      builder: (context, state) =>
          AccountDetailScreen(accountId: state.pathParameters['id']!),
    ),
    GoRoute(
      parentNavigatorKey: _rootNavigatorKey,
      path: '/accounts/:id/edit',
      builder: (context, state) =>
          AccountFormScreen(accountId: state.pathParameters['id']),
    ),
    GoRoute(
      parentNavigatorKey: _rootNavigatorKey,
      path: '/transaction/new',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        return TransactionFormScreen(
          initialType: extra?['type'] as String?,
          templateAmount: extra?['amount'] as double?,
          templateCategoryId: extra?['categoryId'] as String?,
          templateAccountId: extra?['accountId'] as String?,
          templateNote: extra?['note'] as String?,
        );
      },
    ),
    GoRoute(
      parentNavigatorKey: _rootNavigatorKey,
      path: '/plans/new',
      builder: (context, state) => const PlanFormScreen(),
    ),
    GoRoute(
      parentNavigatorKey: _rootNavigatorKey,
      path: '/plans/:id',
      builder: (context, state) =>
          PlanDetailScreen(planId: state.pathParameters['id']!),
    ),
    GoRoute(
      parentNavigatorKey: _rootNavigatorKey,
      path: '/plans/:id/edit',
      builder: (context, state) =>
          PlanFormScreen(planId: state.pathParameters['id']),
    ),
    GoRoute(
      parentNavigatorKey: _rootNavigatorKey,
      path: '/budgets',
      builder: (context, state) => const BudgetsScreen(),
    ),
    GoRoute(
      parentNavigatorKey: _rootNavigatorKey,
      path: '/budgets/new',
      builder: (context, state) => const BudgetFormScreen(),
    ),
    GoRoute(
      parentNavigatorKey: _rootNavigatorKey,
      path: '/recurring',
      builder: (context, state) => const RecurringListScreen(),
    ),
    GoRoute(
      parentNavigatorKey: _rootNavigatorKey,
      path: '/recurring/new',
      builder: (context, state) => const RecurringFormScreen(),
    ),
    GoRoute(
      parentNavigatorKey: _rootNavigatorKey,
      path: '/recurring/:id/edit',
      builder: (context, state) => RecurringFormScreen(recurringId: state.pathParameters['id']),
    ),
  ],
);
