import 'package:material_ui/material_ui.dart';

import '../data/store.dart';
import '../models.dart';
import '../theme.dart';
import 'widgets/confetti.dart';
import 'home_page.dart';
import 'widgets/lizi_motion.dart';
import 'widgets/milk_glass.dart';
import 'widgets/paper_chrome.dart';

enum _StatusFilter { all, current, hasToken, noToken, todayFull }

/// 多账号列表：筛选、选择、批量改组 / 领取 / 删除。
class AccountsPage extends StatefulWidget {
  const AccountsPage({
    super.key,
    this.store,
    this.onCurrentChanged,
    this.onClaimAccount,
    this.onClaimMany,
    this.onRemoved,
    this.claiming = false,
    this.controller,
    this.active = true,
    this.visitEpoch = 0,
  });

  final Store? store;
  final ValueChanged<Account>? onCurrentChanged;
  final ValueChanged<Account>? onClaimAccount;
  final ValueChanged<List<Account>>? onClaimMany;
  final ValueChanged<Iterable<String>>? onRemoved;
  final bool claiming;
  final HomeController? controller;
  final bool active;
  final int visitEpoch;

  @override
  State<AccountsPage> createState() => _AccountsPageState();
}

class _AccountsPageState extends State<AccountsPage> {
  late Store _store;
  bool _loading = true;
  String? _loadError;
  final _searchCtrl = TextEditingController();
  String _query = '';
  String? _groupFilter;
  _StatusFilter _status = _StatusFilter.all;
  bool _selecting = false;
  final Set<String> _checked = {};
  List<String> _selectUniverse = const [];
  bool _burstForFull = false;

  @override
  void initState() {
    super.initState();
    _store = widget.store ?? Store();
    widget.controller?.addListener(_onHome);
    _searchCtrl.addListener(() {
      final q = _searchCtrl.text.trim();
      if (q == _query) return;
      setState(() => _query = q);
    });
    _load();
  }

  @override
  void didUpdateWidget(AccountsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.removeListener(_onHome);
      widget.controller?.addListener(_onHome);
    }
    if (oldWidget.store != widget.store && widget.store != null) {
      _store = widget.store!;
    }
    if (!oldWidget.active && widget.active && mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    widget.controller?.removeListener(_onHome);
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onHome() {
    if (!mounted || !widget.active) return;
    final snap = widget.controller?.snapshot;
    final y = snap?.dailyLimit ?? 0;
    final x = snap?.completedCount ?? 0;
    final nowFull = y > 0 && x >= y;
    if (nowFull && !_burstForFull && (widget.claiming || (snap?.lastClaimStatus?.contains('/') ?? false))) {
      _burstForFull = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !widget.active) return;
        burstConfetti(context, Offset(
          MediaQuery.sizeOf(context).width - 72,
          180,
        ));
      });
    }
    if (!nowFull) _burstForFull = false;
    setState(() {});
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      if (widget.store == null) {
        await _store.load();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = '读取账号失败：$e';
      });
      return;
    }
    if (!mounted) return;
    setState(() => _loading = false);
  }

  Future<void> _afterMutation() async {
    if (!mounted) return;
    setState(() {});
  }

  List<String> get _groupNames {
    final names = <String>{};
    for (final a in _store.accounts) {
      names.add(a.groupLabel);
    }
    final list = names.toList()..sort();
    if (list.contains('未分组')) {
      list.remove('未分组');
      list.insert(0, '未分组');
    }
    return list;
  }

  List<Account> get _visible {
    final q = _query.toLowerCase();
    final currentId = _store.current?.id;
    return [
      for (final a in _store.accounts)
        if (_matches(a, q, currentId)) a,
    ];
  }

  bool _matches(Account a, String q, String? currentId) {
    if (_groupFilter != null && a.groupLabel != _groupFilter) return false;
    switch (_status) {
      case _StatusFilter.all:
        break;
      case _StatusFilter.current:
        if (a.id != currentId) return false;
      case _StatusFilter.hasToken:
        if (!a.jwt.startsWith('eyJ')) return false;
      case _StatusFilter.noToken:
        if (a.jwt.startsWith('eyJ')) return false;
      case _StatusFilter.todayFull:
        if (!_store.todayFull(a.id)) return false;
    }
    if (q.isEmpty) return true;
    return a.email.toLowerCase().contains(q) ||
        a.nickname.toLowerCase().contains(q) ||
        a.groupLabel.toLowerCase().contains(q);
  }

  Future<void> _select(Account account) async {
    if (_selecting) {
      setState(() {
        if (_checked.contains(account.id)) {
          _checked.remove(account.id);
        } else {
          _checked.add(account.id);
        }
      });
      return;
    }
    await _store.setCurrent(account.id);
    widget.onCurrentChanged?.call(account);
    if (!mounted) return;
    setState(() {});
    showPaperToast(context, '已切换');
  }

  void _enterSelect() {
    final ids = [for (final a in _visible) a.id];
    setState(() {
      _selecting = true;
      _selectUniverse = ids;
      _checked.clear();
    });
  }

  void _leaveSelect() {
    setState(() {
      _selecting = false;
      _checked.clear();
      _selectUniverse = const [];
    });
  }

  void _selectAllVisible() {
    setState(() {
      _checked
        ..clear()
        ..addAll(_selectUniverse);
    });
  }

  void _invertVisible() {
    setState(() {
      final next = <String>{};
      for (final id in _selectUniverse) {
        if (!_checked.contains(id)) next.add(id);
      }
      _checked
        ..clear()
        ..addAll(next);
    });
  }

  List<Account> _checkedInOrder() {
    final want = _checked;
    return [
      for (final a in _store.accounts)
        if (want.contains(a.id)) a,
    ];
  }

  Future<void> _confirmDelete(Account account) async {
    final scheme = Theme.of(context).colorScheme;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('删除账号'),
          content: Text(
            '确定删除 ${account.email}？本地保存的密码和令牌会一并清除。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: scheme.error,
                foregroundColor: scheme.onError,
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('删除'),
            ),
          ],
        );
      },
    );
    if (ok != true) return;
    widget.onRemoved?.call([account.id]);
    await _store.deleteAccount(account.id);
    _checked.remove(account.id);
    await _afterMutation();
    _notifyCurrent();
    if (!mounted) return;
    _toast('已删除');
  }

  Future<void> _batchDelete() async {
    final list = _checkedInOrder();
    if (list.isEmpty) return;
    final scheme = Theme.of(context).colorScheme;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('批量删除'),
          content: Text('确定删除 ${list.length} 个账号？密码和令牌会一并清除。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: scheme.error,
                foregroundColor: scheme.onError,
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('删除'),
            ),
          ],
        );
      },
    );
    if (ok != true) return;
    widget.onRemoved?.call([for (final a in list) a.id]);
    await _store.deleteAccounts([for (final a in list) a.id]);
    _leaveSelect();
    _notifyCurrent();
    if (!mounted) return;
    _toast('已删除 ${list.length} 个账号');
  }

  Future<void> _batchGroup() async {
    final list = _checkedInOrder();
    if (list.isEmpty) return;
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('改分组'),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: '组名',
              hintText: '留空则回到未分组',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(ctrl.text),
              child: const Text('确定'),
            ),
          ],
        );
      },
    );
    ctrl.dispose();
    if (name == null) return;
    await _store.setAccountsGroup([for (final a in list) a.id], name);
    await _afterMutation();
    if (!mounted) return;
    _toast(name.trim().isEmpty ? '已移到未分组' : '已改到 ${name.trim()}');
  }

  void _batchClaim() {
    final list = _checkedInOrder();
    if (list.isEmpty) return;
    if (widget.claiming) {
      _toast('已经有号在领，会排队进去');
    }
    widget.onClaimMany?.call(list);
    _leaveSelect();
  }

  void _notifyCurrent() {
    final next = _store.current;
    if (next != null) {
      widget.onCurrentChanged?.call(next);
    } else {
      widget.onCurrentChanged?.call(
        const Account(id: '', email: '', password: ''),
      );
    }
  }

  Future<void> _openFilter() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: StatefulBuilder(
              builder: (ctx, setSheet) {
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const PaperSection(
                      code: 'LIBRARY / FILTER',
                      title: '筛选',
                    ),
                    Text(
                      '领取状态',
                      style: Theme.of(ctx).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 8),
                    PaperChoice<_StatusFilter>(
                      tone: PaperChoiceTone.mist,
                      value: _status,
                      options: const {
                        _StatusFilter.all: '全部',
                        _StatusFilter.current: '当前',
                        _StatusFilter.hasToken: '有令牌',
                        _StatusFilter.noToken: '无令牌',
                        _StatusFilter.todayFull: '今日已满',
                      },
                      onChanged: (v) {
                        setSheet(() => _status = v);
                        setState(() => _status = v);
                      },
                    ),
                    const SizedBox(height: 18),
                    Text(
                      '分组',
                      style: Theme.of(ctx).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 8),
                    PaperChoice<String?>(
                      tone: PaperChoiceTone.mist,
                      value: _groupFilter,
                      options: {
                        null: '全部',
                        for (final g in _groupNames) g: g,
                      },
                      onChanged: (v) {
                        setSheet(() => _groupFilter = v);
                        setState(() => _groupFilter = v);
                      },
                    ),
                    const SizedBox(height: 12),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }

  void _toast(String text) {
    if (!mounted) return;
    showPaperToast(context, text);
  }

  Future<void> _openEditor({Account? existing}) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        return _AccountEditorSheet(
          existing: existing,
          groups: _groupNames,
          onSubmit: (email, password, nickname, group) async {
            if (existing == null) {
              await _store.addAccount(
                email: email,
                password: password,
                nickname: nickname,
                group: group,
              );
            } else {
              await _store.updateAccount(
                existing.copyWith(
                  email: email,
                  password: password.isEmpty ? existing.password : password,
                  nickname: nickname,
                  group: group,
                ),
              );
            }
          },
        );
      },
    );
    if (saved == true) {
      await _afterMutation();
      final current = _store.current;
      if (current != null) {
        widget.onCurrentChanged?.call(current);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: _selecting
          ? null
          : Padding(
              padding: EdgeInsets.only(
                bottom: LiziTheme.dockClearance(context) - 24,
              ),
              child: PaperCircleButton(
                tooltip: '添加账号',
                size: 54,
                filled: true,
                onPressed: _loading ? null : () => _openEditor(),
                child: const Icon(Icons.add_rounded, size: 26),
              ),
            ),
      body: ArchiveGridBackdrop(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              LiziMasthead(
                title: _selecting ? '已选 ${_checked.length}' : '账号',
                code: '02 / ACCOUNTS',
                actions: [
                  if (!_loading && _store.accounts.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: PaperCircleButton(
                        tooltip: _selecting ? '取消选择' : '批量选择',
                        onPressed: _selecting ? _leaveSelect : _enterSelect,
                        child: Icon(
                          _selecting
                              ? Icons.close
                              : Icons.checklist_rtl_rounded,
                          size: 20,
                        ),
                      ),
                    ),
                ],
              ),
              Expanded(child: ScrollEdgeMist(child: _buildBody())),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_loadError != null) {
      final scheme = Theme.of(context).colorScheme;
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline, color: scheme.error),
              const SizedBox(height: 12),
              Text(_loadError!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(onPressed: _load, child: const Text('重试')),
            ],
          ),
        ),
      );
    }
    if (_store.accounts.isEmpty) {
      return const _EmptyAccounts();
    }

    final visible = _visible;
    final currentId = _store.current?.id;
    final scheme = Theme.of(context).colorScheme;
    final hasFilter = _status != _StatusFilter.all || _groupFilter != null;

    return Column(
      children: [
        ArchiveStagger(
          index: 0,
          epoch: widget.visitEpoch,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchCtrl,
                    decoration: const InputDecoration(
                      hintText: '搜索邮箱、备注或分组',
                      prefixIcon: Icon(Icons.search_rounded, size: 20),
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                PressScale(
                  scaleTo: 0.94,
                  child: Tooltip(
                    message: '筛选',
                    child: Material(
                      color: hasFilter
                          ? scheme.primary.withValues(alpha: 0.14)
                          : (scheme.brightness == Brightness.dark
                              ? scheme.surfaceContainerLow
                              : scheme.surfaceContainerLowest),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(
                          color: hasFilter
                              ? scheme.primary.withValues(alpha: 0.35)
                              : scheme.outlineVariant.withValues(alpha: 0.42),
                          width: 0.8,
                        ),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: _openFilter,
                        child: SizedBox(
                          width: 44,
                          height: 44,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              CustomPaint(
                                size: const Size(20, 20),
                                painter: _SlidersPainter(
                                  color: hasFilter
                                      ? scheme.primary
                                      : scheme.onSurfaceVariant,
                                ),
                              ),
                              if (hasFilter)
                                Positioned(
                                  right: 9,
                                  top: 9,
                                  child: Container(
                                    width: 6,
                                    height: 6,
                                    decoration: BoxDecoration(
                                      color: scheme.primary,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        AnimatedSize(
          duration: LiziMotion.enter,
          curve: LiziMotion.settle,
          alignment: Alignment.topCenter,
          child: AnimatedSwitcher(
            duration: LiziMotion.enter,
            switchInCurve: LiziMotion.settle,
            switchOutCurve: LiziMotion.retract,
            child: !_selecting
                ? const SizedBox.shrink(key: ValueKey('batch-off'))
                : Padding(
                    key: const ValueKey('batch-on'),
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest
                            .withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
                        child: Row(
                          children: [
                            Expanded(
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: [
                                    _MistChip(
                                      icon: Icons.done_all,
                                      label: '全选',
                                      onTap: _selectAllVisible,
                                    ),
                                    _MistChip(
                                      icon: Icons.swap_horiz,
                                      label: '反选',
                                      onTap: _invertVisible,
                                    ),
                                    _MistChip(
                                      icon: Icons.card_giftcard_outlined,
                                      label: '领取',
                                      emphasized: true,
                                      onTap:
                                          _checked.isEmpty ? null : _batchClaim,
                                    ),
                                    _MistChip(
                                      icon: Icons.folder_outlined,
                                      label: '改组',
                                      onTap:
                                          _checked.isEmpty ? null : _batchGroup,
                                    ),
                                    _MistChip(
                                      icon: Icons.delete_outline,
                                      label: '删除',
                                      danger: true,
                                      onTap: _checked.isEmpty
                                          ? null
                                          : _batchDelete,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '${_checked.length}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                        ),
                      ),
                    ),
                  ),
          ),
        ),
        Expanded(
          child: visible.isEmpty
              ? const _FilterEmpty()
              : ListView(
                  primary: false,
                  padding: EdgeInsets.fromLTRB(
                    16,
                    0,
                    16,
                    LiziTheme.dockClearance(context) + 84,
                  ),
                  children: [
                    ArchiveStagger(
                      index: 1,
                      epoch: widget.visitEpoch,
                      child: PaperGroupCard(
                        dividerIndent: 60,
                        children: [
                          for (final account in visible)
                            Builder(
                              builder: (_) {
                                final live =
                                    widget.controller?.liveOf(account.id);
                                final today =
                                    live ?? _store.todayProgress(account.id);
                                final claimingThis =
                                    widget.controller?.isClaiming(account.id) ==
                                        true;
                                final queuedThis =
                                    widget.controller?.isQueued(account.id) ==
                                        true;
                                return _AccountTile(
                                  account: account,
                                  selected: account.id == currentId,
                                  selecting: _selecting,
                                  checked: _checked.contains(account.id),
                                  claiming: claimingThis,
                                  queued: queuedThis,
                                  completed: today.$1,
                                  dailyLimit: today.$2,
                                  claimedTotal:
                                      _store.claimedCountFor(account.id),
                                  successRate:
                                      _store.successRateFor(account.id),
                                  onTap: () => _select(account),
                                  onEdit: () => _openEditor(existing: account),
                                  onDelete: () => _confirmDelete(account),
                                  onClaim: widget.onClaimAccount == null ||
                                          claimingThis
                                      ? null
                                      : () => widget.onClaimAccount!(account),
                                );
                              },
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _EmptyAccounts extends StatelessWidget {
  const _EmptyAccounts();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(32, 24, 32, 88),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.person_add_alt_1_outlined,
              size: 40,
              color: scheme.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text('暂无账号', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(
              '添加邮箱和密码后即可切换当前账号。密码和令牌不会出现在列表里。',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterEmpty extends StatelessWidget {
  const _FilterEmpty();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(32, 24, 32, 88),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.filter_alt_off_outlined, color: scheme.onSurfaceVariant),
            const SizedBox(height: 12),
            const Text('没有符合筛选的账号'),
            const SizedBox(height: 6),
            Text(
              '换关键词、分组或状态再试。',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountTile extends StatelessWidget {
  const _AccountTile({
    required this.account,
    required this.selected,
    required this.selecting,
    required this.checked,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
    this.onClaim,
    this.claiming = false,
    this.queued = false,
    this.completed = 0,
    this.dailyLimit = 3,
    this.claimedTotal = 0,
    this.successRate = 0,
  });

  final Account account;
  final bool selected;
  final bool selecting;
  final bool checked;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback? onClaim;
  final bool claiming;
  final bool queued;
  final int completed;
  final int dailyLimit;
  final int claimedTotal;
  final double successRate;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final nick = account.nickname.trim();
    final mail = account.email.trim();
    final titledByMail = nick.isEmpty || nick == mail;
    final title = titledByMail ? mail : nick;
    final metaParts = <String>[
      if (!titledByMail) mail,
      if (account.group.trim().isNotEmpty) account.groupLabel,
    ];
    final y = dailyLimit <= 0 ? 3 : dailyLimit;
    final x = completed.clamp(0, y);
    final done = x >= y;
    final progress = x / y;

    return InkWell(
      onTap: () {
        LiziHaptics.selection(context);
        onTap();
      },
      child: AnimatedContainer(
        duration: LiziMotion.enter,
        curve: LiziMotion.settle,
        color: selected
            ? scheme.primary.withValues(alpha: 0.055)
            : Colors.transparent,
        padding: const EdgeInsets.fromLTRB(14, 13, 8, 13),
        child: Row(
          children: [
            AnimatedSwitcher(
              duration: LiziMotion.enter,
              switchInCurve: LiziMotion.springOut,
              transitionBuilder: (child, anim) => ScaleTransition(
                scale: Tween<double>(begin: 0.82, end: 1.0).animate(anim),
                child: FadeTransition(opacity: anim, child: child),
              ),
              child: selecting
                  ? Padding(
                      key: ValueKey('sel-$checked'),
                      padding: const EdgeInsets.only(right: 12),
                      child: Icon(
                        checked
                            ? Icons.check_circle_rounded
                            : Icons.circle_outlined,
                        size: 22,
                        color: checked ? scheme.primary : scheme.outline,
                      ),
                    )
                  : Padding(
                      key: ValueKey('av-$selected'),
                      padding: const EdgeInsets.only(right: 12),
                      child: AnimatedContainer(
                        duration: LiziMotion.enter,
                        curve: LiziMotion.settle,
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: selected
                              ? scheme.primary
                              : scheme.surfaceContainerHigh,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          selected
                              ? Icons.check_rounded
                              : Icons.person_outline_rounded,
                          size: 17,
                          color: selected
                              ? scheme.onPrimary
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 14.5,
                            color: scheme.onSurface,
                          ),
                        ),
                      ),
                      if (selected) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.primary.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '当前',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: scheme.primary,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (metaParts.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      metaParts.join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: 4),
                  Text(
                    '今日 $x/$y · 累计 $claimedTotal · ${(successRate * 100).round()}%',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: scheme.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
            if (!selecting) ...[
              const SizedBox(width: 8),
              // 行内仅保留 1 个清爽的无阴影主操作钮 + 1 个收纳编辑/删除的更多菜单
              PressScale(
                enabled: onClaim != null,
                scaleTo: 0.92,
                child: ClaimRing(
                  progress: progress,
                  size: 40,
                  stroke: 2.0,
                  child: Material(
                    color: done
                        ? scheme.primary.withValues(alpha: 0.14)
                        : scheme.primary,
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: onClaim,
                      child: SizedBox(
                        width: 32,
                        height: 32,
                        child: Tooltip(
                          message: claiming
                              ? '领取中'
                              : (queued ? '排队中' : (done ? '今日已满' : '领取')),
                          child: AnimatedSwitcher(
                            duration: LiziMotion.enter,
                            switchInCurve: LiziMotion.springOut,
                            transitionBuilder: (child, anim) => ScaleTransition(
                              scale: Tween<double>(begin: 0.72, end: 1.0)
                                  .animate(anim),
                              child: FadeTransition(opacity: anim, child: child),
                            ),
                            child: Icon(
                              key: ValueKey('$claiming-$done'),
                              claiming
                                  ? Icons.hourglass_top_rounded
                                  : (done
                                      ? Icons.check_rounded
                                      : Icons.card_giftcard_rounded),
                              size: 16,
                              color: done ? scheme.primary : scheme.onPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              PopupMenuButton<String>(
                tooltip: '更多操作',
                padding: EdgeInsets.zero,
                icon: Icon(
                  Icons.more_vert_rounded,
                  size: 20,
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.8),
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                onSelected: (v) {
                  if (v == 'edit') onEdit();
                  if (v == 'delete') onDelete();
                },
                itemBuilder: (ctx) => [
                  const PopupMenuItem(
                    value: 'edit',
                    child: Row(
                      children: [
                        Icon(Icons.edit_outlined, size: 18),
                        SizedBox(width: 10),
                        Text('编辑账号'),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: Row(
                      children: [
                        Icon(
                          Icons.delete_outline_rounded,
                          size: 18,
                          color: scheme.error,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          '删除账号',
                          style: TextStyle(color: scheme.error),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AccountEditorSheet extends StatefulWidget {
  const _AccountEditorSheet({
    required this.existing,
    required this.onSubmit,
    required this.groups,
  });

  final Account? existing;
  final List<String> groups;
  final Future<void> Function(
    String email,
    String password,
    String nickname,
    String group,
  ) onSubmit;

  @override
  State<_AccountEditorSheet> createState() => _AccountEditorSheetState();
}

class _AccountEditorSheetState extends State<_AccountEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _emailCtrl;
  late final TextEditingController _pwdCtrl;
  late final TextEditingController _nickCtrl;
  late final TextEditingController _groupCtrl;
  bool _obscure = true;
  bool _busy = false;
  String? _error;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _emailCtrl = TextEditingController(text: existing?.email ?? '');
    _pwdCtrl = TextEditingController();
    _nickCtrl = TextEditingController(
      text: existing == null || existing.nickname == existing.email
          ? ''
          : existing.nickname,
    );
    _groupCtrl = TextEditingController(text: existing?.group ?? '');
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _pwdCtrl.dispose();
    _nickCtrl.dispose();
    _groupCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final form = _formKey.currentState;
    if (form != null && !form.validate()) return;
    final email = _emailCtrl.text.trim();
    final password = _pwdCtrl.text;
    final nickname = _nickCtrl.text.trim();
    final group = _groupCtrl.text.trim();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onSubmit(email, password, nickname, group);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on StateError catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = '保存失败：$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + inset),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _isEdit ? '编辑账号' : '添加账号',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              Text(
                _isEdit
                    ? '密码留空则保持原密码。列表不会显示完整密码或令牌。'
                    : '密码仅保存在本机，不会出现在列表里。',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              if (_error != null) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: scheme.errorContainer,
                    borderRadius: BorderRadius.circular(LiziTheme.radiusControl),
                  ),
                  child: Text(
                    _error!,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: scheme.onErrorContainer,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              TextFormField(
                controller: _emailCtrl,
                enabled: !_busy,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(labelText: '邮箱'),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return '请填写邮箱';
                  if (!v.contains('@')) return '邮箱格式不正确';
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _pwdCtrl,
                enabled: !_busy,
                obscureText: _obscure,
                autofillHints: const [AutofillHints.password],
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: _isEdit ? '密码（留空不改）' : '密码',
                  suffixIcon: IconButton(
                    tooltip: _obscure ? '显示密码' : '隐藏密码',
                    onPressed: () => setState(() => _obscure = !_obscure),
                    icon: Icon(
                      _obscure
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  ),
                ),
                validator: (v) {
                  if (_isEdit) return null;
                  if (v == null || v.isEmpty) return '请填写密码';
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _nickCtrl,
                enabled: !_busy,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: '备注名（可选）',
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _groupCtrl,
                enabled: !_busy,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _save(),
                decoration: InputDecoration(
                  labelText: '分组（可选）',
                  hintText: widget.groups.isEmpty
                      ? '例如 主号'
                      : widget.groups.where((g) => g != '未分组').join(' / '),
                ),
              ),
              if (_isEdit) ...[
                const SizedBox(height: 16),
                Text(
                  'userId：${widget.existing!.userId.isEmpty ? '未绑定' : widget.existing!.userId}',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  '令牌：${_jwtPrefix(widget.existing!.jwt)}',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontFamily: 'monospace',
                  ),
                ),
              ],
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _busy ? null : _save,
                child: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(_isEdit ? '保存' : '添加'),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: _busy ? null : () => Navigator.of(context).pop(false),
                child: const Text('取消'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _jwtPrefix(String jwt) {
  final t = jwt.trim();
  if (t.isEmpty) return '未保存';
  final take = t.length < 12 ? t.length : 12;
  return '${t.substring(0, take)}…';
}

/// 参考库筛选钮：三条不等长横线，中间带圆点。
class _SlidersPainter extends CustomPainter {
  const _SlidersPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    final w = size.width;
    final h = size.height;
    final ys = [h * 0.28, h * 0.5, h * 0.72];
    final knobs = [w * 0.62, w * 0.38, w * 0.7];
    for (var i = 0; i < 3; i++) {
      final y = ys[i];
      canvas.drawLine(Offset(w * 0.18, y), Offset(w * 0.82, y), stroke);
      canvas.drawCircle(Offset(knobs[i], y), 2.4, fill);
    }
  }

  @override
  bool shouldRepaint(covariant _SlidersPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _MistChip extends StatelessWidget {
  const _MistChip({
    required this.label,
    this.icon,
    this.onTap,
    this.emphasized = false,
    this.danger = false,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool emphasized;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = onTap != null;
    final Color bg;
    final Color fg;
    if (!enabled) {
      bg = Colors.transparent;
      fg = scheme.onSurfaceVariant.withValues(alpha: 0.38);
    } else if (danger) {
      bg = scheme.error.withValues(alpha: 0.12);
      fg = scheme.error;
    } else if (emphasized) {
      bg = scheme.primary;
      fg = scheme.onPrimary;
    } else {
      bg = Colors.transparent;
      fg = scheme.onSurface;
    }
    return PressScale(
      enabled: enabled,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: LiziMotion.contact,
          curve: LiziMotion.ease,
          margin: const EdgeInsets.only(right: 4),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 15, color: fg),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
