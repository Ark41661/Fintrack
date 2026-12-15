import 'package:fintrack/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class MainShell extends StatelessWidget {
  const MainShell({super.key, required this.child});

  final Widget child;

  int _currentIndex(BuildContext context) {
    final location = GoRouterState.of(context).uri.path;
    if (location.startsWith('/transactions') || location.startsWith('/accounts')) return 1;
    if (location.startsWith('/plans') || location.startsWith('/budgets') || location.startsWith('/recurring')) return 2;
    if (location.startsWith('/reports')) return 3;
    if (location.startsWith('/settings')) return 4;
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final index = _currentIndex(context);

    return Scaffold(
      backgroundColor: AppTheme.bgSlate,
      body: child,
      bottomNavigationBar: Container(
        padding: EdgeInsets.only(
          left: 12,
          right: 12,
          top: 10,
          bottom: MediaQuery.of(context).padding.bottom + 10,
        ),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: AppTheme.borderSlate)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _NavItem(
              index: 0,
              activeIndex: index,
              label: 'Beranda',
              icon: Icons.home_rounded,
              onTap: () => context.go('/'),
            ),
            _NavItem(
              index: 1,
              activeIndex: index,
              label: 'Rekening',
              icon: Icons.wallet_rounded,
              onTap: () => context.go('/transactions'),
            ),
            _NavItem(
              index: 2,
              activeIndex: index,
              label: 'Rencana',
              icon: Icons.track_changes_rounded,
              onTap: () => context.go('/plans'),
            ),
            _NavItem(
              index: 3,
              activeIndex: index,
              label: 'Analitik',
              icon: Icons.bar_chart_rounded,
              onTap: () => context.go('/reports'),
            ),
            _NavItem(
              index: 4,
              activeIndex: index,
              label: 'Setelan',
              icon: Icons.settings_rounded,
              onTap: () => context.go('/settings'),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.index,
    required this.activeIndex,
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final int index;
  final int activeIndex;
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isActive = index == activeIndex;

    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          height: 50,
          margin: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(
            color: isActive ? AppTheme.royalBlue : Colors.transparent,
            borderRadius: BorderRadius.circular(16),
            boxShadow: isActive
                ? [
                    BoxShadow(
                      color: AppTheme.royalBlue.withOpacity(0.25),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    )
                  ]
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 20,
                color: isActive ? Colors.white : AppTheme.textSlate500,
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: isActive ? Colors.white : AppTheme.textSlate500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
