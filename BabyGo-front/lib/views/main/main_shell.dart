import 'package:flutter/material.dart';
import 'package:babygo_front/theme/app_theme.dart';
import 'package:babygo_front/views/home/home_view.dart';
import 'package:babygo_front/views/together/together_view.dart';
import 'package:babygo_front/widgets/star_bubble.dart';

/// 底部三个位置：我 / AI / 一起。
///
/// 中间的 AI 不是一个页面，而是一个随时能开口的入口：点开就是那颗星的气泡，
/// 说完就收，不打断你正在看的这一页。所以它凸出来一圈，和左右两个 tab 区分开。
class MainShell extends StatefulWidget {
  const MainShell({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  late int _tab = widget.initialTab;

  late final List<Widget> _pages = [
    HomeView(),
    const TogetherView(),
  ];

  void _switch(int index) => setState(() => _tab = index);

  Future<void> _openAi() async {
    final applied = await openStarBubble(kidMode: false);
    if (applied == true) _switch(0);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _tab, children: _pages),
      bottomNavigationBar: SizedBox(
        height: 78,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.bottomCenter,
          children: [
            // 底栏本体：只画我 / 一起，中间给 AI 留出位置
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 58,
              child: Container(
                decoration: const BoxDecoration(
                  color: Colors.white,
                  boxShadow: [
                    BoxShadow(
                        color: Color(0x0F1B2559),
                        blurRadius: 12,
                        offset: Offset(0, -2)),
                  ],
                ),
                child: Row(
                  children: [
                    Expanded(child: _tabItem(0, Icons.self_improvement_outlined,
                        Icons.self_improvement_rounded, '我')),
                    const SizedBox(width: 76),
                    Expanded(child: _tabItem(1, Icons.people_outline_rounded,
                        Icons.people_rounded, '一起')),
                  ],
                ),
              ),
            ),
            // AI：凸出来的那一颗。标签也算点击区，不然点字没反应
            Positioned(
              bottom: 26,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _openAi,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _AiButton(onTap: _openAi),
                    const SizedBox(height: 2),
                    const Text('AI',
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppTokens.textSecondary)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tabItem(int index, IconData icon, IconData active, String label) {
    final selected = _tab == index;
    final color = selected ? AppTokens.primary : AppTokens.textSecondary;
    return InkWell(
      onTap: () => _switch(index),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(selected ? active : icon, size: 22, color: color),
          const SizedBox(height: 3),
          Text(label,
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: color)),
        ],
      ),
    );
  }
}

class _AiButton extends StatelessWidget {
  const _AiButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 54,
        height: 54,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppTokens.primary, Color(0xFF7B6BFF)],
          ),
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: [
            BoxShadow(
                color: AppTokens.primary.withOpacity(0.35),
                blurRadius: 16,
                offset: const Offset(0, 6)),
          ],
        ),
        child: const Text(
          'AI',
          style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              letterSpacing: 0.5),
        ),
      ),
    );
  }
}
