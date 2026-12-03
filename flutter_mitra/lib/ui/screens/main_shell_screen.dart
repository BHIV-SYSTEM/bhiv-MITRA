import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants.dart';
import '../../state/auth_provider.dart';
import '../../state/chat_provider.dart';
import '../widgets/mitra_floating_orb.dart';
import 'home_companion_screen.dart';
import 'analytics_screen.dart';
import 'calendar_screen.dart';
import 'tasks_screen.dart';
import 'reminders_screen.dart';
import 'knowledge_screen.dart';
import 'workflows_screen.dart';

class MainShellScreen extends StatefulWidget {
  const MainShellScreen({super.key});

  @override
  State<MainShellScreen> createState() => _MainShellScreenState();
}

class _MainShellScreenState extends State<MainShellScreen> {
  int _selectedIndex = 0;

  static const List<String> _titles = [
    'MITRA Companion',
    'Analytics & Habits',
    'Calendar',
    'Tasks',
    'Reminders',
    'Knowledge',
    'Workflows',
  ];

  static const List<IconData> _icons = [
    Icons.chat_bubble_outline,
    Icons.trending_up,
    Icons.calendar_today,
    Icons.check_box_outlined,
    Icons.notifications_none,
    Icons.menu_book_outlined,
    Icons.play_arrow_outlined,
  ];

  Widget _buildBody() {
    switch (_selectedIndex) {
      case 0:
        return HomeCompanionScreen(
          onNavigateTab: (idx) => setState(() => _selectedIndex = idx),
        );
      case 1:
        return const AnalyticsScreen();
      case 2:
        return const CalendarScreen();
      case 3:
        return const TasksScreen();
      case 4:
        return const RemindersScreen();
      case 5:
        return const KnowledgeScreen();
      case 6:
        return const WorkflowsScreen();
      default:
        return const HomeCompanionScreen();
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final chat = context.watch<ChatProvider>();

    return Scaffold(
      backgroundColor: MitraConstants.bgDark,
      appBar: AppBar(
        backgroundColor: MitraConstants.surfaceDark,
        elevation: 0,
        title: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: MitraConstants.primaryIndigo.withOpacity(0.15),
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: MitraConstants.primaryIndigo.withOpacity(0.35)),
              ),
              child: const Icon(Icons.bolt, color: MitraConstants.primaryPurpleGlow, size: 16),
            ),
            const SizedBox(width: 8),
            Text(
              _selectedIndex == 0 ? 'MITRA' : _titles[_selectedIndex],
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.white),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: MitraConstants.overlayDark,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: MitraConstants.borderDark),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(radius: 3.5, backgroundColor: MitraConstants.accentGreen),
                  SizedBox(width: 4),
                  Text('Active', style: TextStyle(fontSize: 10, color: MitraConstants.accentGreen, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (_selectedIndex == 0)
            IconButton(
              icon: const Icon(Icons.refresh, color: MitraConstants.textMuted),
              tooltip: 'New Chat',
              onPressed: () => chat.clearConversation(userId: auth.userId),
            ),
        ],
      ),
      drawer: Drawer(
        backgroundColor: MitraConstants.surfaceDark,
        child: SafeArea(
          child: Column(
            children: [
              // Top Brand + New Chat Button (ChatGPT style)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: MitraConstants.primaryPurpleGlow.withValues(alpha: 0.6)),
                          ),
                          child: ClipOval(
                            child: Image.asset(chat.activeAvatarPath, fit: BoxFit.cover),
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'MITRA AI',
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    InkWell(
                      onTap: () {
                        chat.clearConversation(userId: auth.userId);
                        setState(() => _selectedIndex = 0);
                        Navigator.pop(context);
                      },
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: MitraConstants.cardDark,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: MitraConstants.borderDark),
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.edit_square, color: Colors.white, size: 17),
                            SizedBox(width: 10),
                            Text(
                              'New chat',
                              style: TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w500),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Scrollable Navigation + Recents Chat History
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 10),
                  children: [
                    ...List.generate(_titles.length, (index) {
                      final selected = _selectedIndex == index;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 2),
                        decoration: BoxDecoration(
                          color: selected ? MitraConstants.primaryIndigo.withValues(alpha: 0.18) : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: ListTile(
                          dense: true,
                          visualDensity: const VisualDensity(vertical: -2),
                          leading: Icon(
                            _icons[index],
                            color: selected ? MitraConstants.primaryPurpleGlow : MitraConstants.textMuted,
                            size: 18,
                          ),
                          title: Text(
                            _titles[index],
                            style: TextStyle(
                              color: selected ? Colors.white : MitraConstants.textSecondary,
                              fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
                              fontSize: 13.5,
                            ),
                          ),
                          onTap: () {
                            setState(() => _selectedIndex = index);
                            Navigator.pop(context);
                          },
                        ),
                      );
                    }),

                    // Recents Section (ChatGPT-style saved chat history)
                    const Padding(
                      padding: EdgeInsets.fromLTRB(10, 14, 10, 6),
                      child: Text(
                        'Recents',
                        style: TextStyle(
                          color: MitraConstants.textMuted,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (chat.sessions.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        child: Text(
                          'No recent chats yet',
                          style: TextStyle(color: MitraConstants.textMuted, fontSize: 12),
                        ),
                      )
                    else
                      ...chat.sessions.map((session) {
                        final isCurrent = chat.activeSessionId == session.id && _selectedIndex == 0;
                        return Container(
                          margin: const EdgeInsets.only(bottom: 2),
                          decoration: BoxDecoration(
                            color: isCurrent ? MitraConstants.overlayDark : Colors.transparent,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: ListTile(
                            dense: true,
                            visualDensity: const VisualDensity(vertical: -3),
                            contentPadding: const EdgeInsets.only(left: 10, right: 4),
                            title: Text(
                              session.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: isCurrent ? Colors.white : MitraConstants.textSecondary,
                                fontSize: 13,
                              ),
                            ),
                            trailing: IconButton(
                              icon: const Icon(Icons.delete_outline, size: 15, color: MitraConstants.textMuted),
                              onPressed: () => chat.deleteSession(session.id),
                            ),
                            onTap: () {
                              chat.switchSession(session.id);
                              setState(() => _selectedIndex = 0);
                              Navigator.pop(context);
                            },
                          ),
                        );
                      }),
                  ],
                ),
              ),

              const Divider(color: MitraConstants.borderDark, height: 1),
              ListTile(
                leading: CircleAvatar(
                  radius: 14,
                  backgroundColor: MitraConstants.primaryIndigo,
                  child: Text(
                    auth.userName.isNotEmpty ? auth.userName[0].toUpperCase() : 'G',
                    style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                ),
                title: Text(
                  auth.userName,
                  style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w500),
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  auth.isGuest ? 'Guest · Tap to Sign In' : 'Signed In · Tap to Logout',
                  style: const TextStyle(color: MitraConstants.textMuted, fontSize: 11),
                ),
                trailing: Icon(
                  auth.isGuest ? Icons.login : Icons.logout,
                  color: MitraConstants.textMuted,
                  size: 18,
                ),
                onTap: () async {
                  Navigator.pop(context);
                  if (auth.isGuest) {
                    Navigator.of(context).pushReplacementNamed('/login');
                  } else {
                    await auth.logout();
                    if (mounted) {
                      Navigator.of(context).pushReplacementNamed('/login');
                    }
                  }
                },
              ),
            ],
          ),
        ),
      ),
      body: Stack(
        children: [
          _buildBody(),
          const MitraFloatingOrb(),
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        backgroundColor: MitraConstants.surfaceDark,
        type: BottomNavigationBarType.fixed,
        selectedItemColor: MitraConstants.primaryPurpleGlow,
        unselectedItemColor: MitraConstants.textMuted,
        selectedFontSize: 11,
        unselectedFontSize: 11,
        currentIndex: _bottomNavIndex(_selectedIndex),
        onTap: (tabIdx) {
          const mapping = [0, 1, 2, 3, 6]; // Chat, Analytics, Calendar, Tasks, Workflows
          setState(() => _selectedIndex = mapping[tabIdx]);
        },
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.chat_bubble_outline), label: 'Chat'),
          BottomNavigationBarItem(icon: Icon(Icons.trending_up), label: 'Analytics'),
          BottomNavigationBarItem(icon: Icon(Icons.calendar_today), label: 'Calendar'),
          BottomNavigationBarItem(icon: Icon(Icons.check_box_outlined), label: 'Tasks'),
          BottomNavigationBarItem(icon: Icon(Icons.play_circle_outline), label: 'Workflows'),
        ],
      ),
    );
  }

  int _bottomNavIndex(int screenIndex) {
    switch (screenIndex) {
      case 0:
        return 0;
      case 1:
        return 1;
      case 2:
        return 2;
      case 3:
        return 3;
      case 6:
        return 4;
      default:
        return 0;
    }
  }
}
