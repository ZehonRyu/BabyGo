import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:babygo_front/services/api_service.dart';
import 'package:babygo_front/services/goal_service.dart';
import 'package:babygo_front/theme/app_theme.dart';
import 'package:babygo_front/utils/safe.dart';

/// 首页右下角那个圆形入口：平时就是 logo，按一下铺一张聊天气泡。
///
/// 为什么不是一整条底栏：底栏永远占着一屏最贵的位置，而它是「偶尔才用」的东西。
/// 所以现在改成悬浮球 + 覆盖层——点开盖住当前页面，关掉原样露出来。
///
/// 气泡里的对话【只活在这一次会话里】：组件销毁即清空，不写本地、不带回上一页。
/// 想留的是目标——点了「就这么定」才会真正落库，别的一律不落地。
Future<bool?> openStarBubble({
  bool kidMode = false,
  int? childId,
  String? childName,
  String? preset,
  Map<String, dynamic>? current,
}) {
  return showGeneralDialog<bool>(
    context: Get.context!,
    barrierDismissible: false,
    barrierColor: Colors.black.withOpacity(0.35),
    barrierLabel: '关闭小星',
    transitionDuration: const Duration(milliseconds: 240),
    pageBuilder: (_, __, ___) => StarBubble(
      kidMode: kidMode,
      childId: childId,
      childName: childName,
      preset: preset,
      current: current,
    ),
    transitionBuilder: (context, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.94, end: 1).animate(curved),
          alignment: const Alignment(1, 1),
          child: child,
        ),
      );
    },
  );
}

class _Turn {
  final String role; // me | star
  final String text;
  const _Turn(this.role, this.text);
}

/// 打开时说的话：每次都从同一句开始，不假装记得上一轮。
const _greetings = {
  false: '我在。想改点什么，或者只是想吐槽两句都行。',
  true: '小星在。今天想做什么？说给我听听。',
};

class StarBubble extends StatefulWidget {
  final bool kidMode;
  final int? childId;
  final String? childName;

  /// 进来就先替用户说一句（教练页那些示例句点一下就进来）
  final String? preset;

  /// 带着已有草案进来：接着说就是「改这张」，不是从零再问一遍
  final Map<String, dynamic>? current;

  const StarBubble({
    super.key,
    required this.kidMode,
    this.childId,
    this.childName,
    this.preset,
    this.current,
  });

  @override
  State<StarBubble> createState() => _StarBubbleState();
}

class _StarBubbleState extends State<StarBubble>
    with SingleTickerProviderStateMixin {
  final ApiService _api = Get.find();
  final GoalService _goalApi = Get.find();

  final List<_Turn> _turns = [];
  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();

  late final AnimationController _breath;
  bool _sending = false;
  bool _committing = false;
  bool _applied = false;
  Map<String, dynamic>? _draft;

  /// 参与哪一方的目标：家长默认自己，孩子端固定为孩子自己。
  String _subjectType = 'user';
  int? _subjectId;
  List<Map<String, dynamic>> _children = const [];

  /// 语音：能听就用麦克风，听不了就老老实实打字——不让「用不了」变成「用不了也不说」。
  final stt.SpeechToText _speech = stt.SpeechToText();
  bool _speechTried = false;
  bool _speechReady = false;
  bool _listening = false;
  String _heard = '';

  Color get _accent =>
      widget.kidMode ? AppTokens.kidPrimary : AppTokens.primary;

  @override
  void initState() {
    super.initState();
    _breath = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat(reverse: true);

    if (widget.kidMode) {
      _subjectType = 'child';
      _subjectId = widget.childId;
    }
    _turns.add(_Turn('star', _greetings[widget.kidMode]!));
    if (widget.current != null) {
      _draft = Map<String, dynamic>.from(widget.current!);
      _turns.add(_Turn('star', '这张还在。想改哪一句，直接说。'));
    }
    if (!widget.kidMode) _loadChildren();
    final preset = widget.preset?.trim();
    if (preset != null && preset.isNotEmpty) {
      // 等第一帧再发，否则还没挂到树上就 setState
      WidgetsBinding.instance.addPostFrameCallback((_) => _send(preset));
    }
  }

  @override
  void dispose() {
    // 离开页面，这一轮说过的话就丢掉——用户明确要的就是这个行为
    _turns.clear();
    if (_listening) {
      try {
        _speech.stop();
      } catch (_) {}
    }
    _breath.dispose();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(Get.context!).showSnackBar(
      SnackBar(
        content: Text(text, style: const TextStyle(fontSize: 13)),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  /// 说一句 → 识别成文字塞进输入框，用户看一眼再按发送，不替他把话发出去。
  Future<void> _toggleVoice() async {
    if (_listening) {
      try {
        await _speech.stop();
      } catch (_) {}
      if (mounted) setState(() => _listening = false);
      return;
    }

    if (!_speechTried) {
      _speechTried = true;
      try {
        _speechReady = await _speech.initialize(
          onError: (_) {
            if (!mounted) return;
            setState(() => _listening = false);
            _toast('没听清，再说一次或者直接打字');
          },
          onStatus: (s) {
            if (!mounted) return;
            if (s == 'done' || s == 'notListening') {
              setState(() => _listening = false);
            }
          },
        );
      } catch (_) {
        _speechReady = false;
      }
    }

    if (!_speechReady) {
      _toast('这里用不了麦克风，打字说也一样');
      return;
    }

    setState(() {
      _listening = true;
      _heard = '';
    });
    try {
      await _speech.listen(
        onResult: (r) {
          if (!mounted) return;
          setState(() {
            _heard = r.recognizedWords.trim();
            if (_heard.isNotEmpty) {
              _input.text = _heard;
              _input.selection =
                  TextSelection.collapsed(offset: _input.text.length);
            }
            if (r.finalResult) _listening = false;
          });
        },
        listenOptions: stt.SpeechListenOptions(
          localeId: 'zh-CN',
          listenFor: const Duration(seconds: 20),
          pauseFor: const Duration(seconds: 3),
        ),
      );
    } catch (_) {
      if (mounted) setState(() => _listening = false);
      _toast('麦克风打不开，打字说也一样');
    }
  }

  Future<void> _loadChildren() async {
    try {
      final list = await _api.getChildren();
      if (!mounted) return;
      setState(() {
        _children = list
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      });
    } catch (_) {}
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _send(String raw) async {
    final text = raw.trim();
    if (text.isEmpty || _sending || _committing) return;
    if (_listening) {
      try {
        await _speech.stop();
      } catch (_) {}
      _listening = false;
    }
    _input.clear();
    setState(() {
      _turns.add(_Turn('me', text));
      _sending = true;
    });
    _scrollToEnd();

    try {
      final data = await _api.assistantChat(
        messages: _turns
            .map((t) => {'role': t.role == 'me' ? 'user' : 'assistant', 'text': t.text})
            .toList(),
        subjectType: _subjectType,
        subjectId: _subjectId,
        current: _draft,
      );
      if (!mounted) return;
      final say = Safe.str(data['say']);
      final draft = data['draft'];
      setState(() {
        if (say.isNotEmpty) _turns.add(_Turn('star', say));
        // 新草案覆盖旧草案：它是在旧的基础上改出来的
        if (draft is Map) {
          _draft = Map<String, dynamic>.from(draft);
        }
        _sending = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _turns.add(_Turn(
          'star',
          ApiService.serverMessage(e) ?? '这会儿有点卡，等下再说一次？',
        ));
        _sending = false;
      });
    }
    _scrollToEnd();
  }

  Future<void> _commit() async {
    final draft = _draft;
    if (draft == null || _committing) return;
    setState(() => _committing = true);
    try {
      final goal = await _goalApi.commit({
        'title': draft['title'],
        'why': draft['why'],
        'kind': draft['kind'],
        'daily_target': draft['daily_target'],
        'unit': draft['unit'],
        'times_per_week': draft['times_per_week'],
        'period_days': draft['period_days'],
        'reward_score': draft['reward_score'],
        'first_step': draft['first_step'],
        'subject_type': _subjectType,
        if (_subjectId != null) 'subject_id': _subjectId,
      });
      if (!mounted) return;
      final pending = Safe.str(goal['status']) == 'pending';
      setState(() {
        _draft = null;
        _committing = false;
        _applied = true;
        _turns.add(_Turn(
          'star',
          pending
              ? '发过去了。等${widget.childName ?? '他'}自己点同意，才开始算。'
              : '开始了。今天先做这一件：${Safe.str(goal['first_step'], '做完第一次')}',
        ));
      });
      _scrollToEnd();
    } catch (e) {
      if (!mounted) return;
      setState(() => _committing = false);
      Get.snackbar('没建成',
          ApiService.serverMessage(e) ?? '稍后再试一次',
          snackPosition: SnackPosition.BOTTOM);
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    // 气泡贴着底部、从圆球那儿长出来。底栏固定 96 高，
    // 不能把球塞进 Column 里——那会把底栏顶到屏幕外面去。
    return Scaffold(
      backgroundColor: Colors.transparent,
      resizeToAvoidBottomInset: true,
      body: Stack(
        children: [
          Positioned.fill(
            child: Padding(
              // 底部留 96：既让出屏幕底栏（我/一起），也给右下角的收起键腾位置
              padding: EdgeInsets.fromLTRB(10, 8 + media.padding.top * 0.3, 10, 96),
              child: Column(
                children: [
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: widget.kidMode ? AppTokens.kidBg : Colors.white,
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.16),
                            blurRadius: 28,
                            offset: const Offset(0, 12),
                          ),
                        ],
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: GestureDetector(
                        // 点空白处收键盘，不要误关气泡
                        onTap: () => FocusScope.of(context).unfocus(),
                        child: Column(
                          children: [
                            _header(),
                            Expanded(child: _messageList()),
                            if (_draft != null) _draftCard(_draft!),
                            _composer(),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          // 收起键贴着卡片右下角，就在原来那颗星的位置附近，手指不用重新找。
          // 注意：卡片底部预留了 96 的空白，所以这里是「在空白里」，不能改小，
          // 否则会压到输入框的发送键上（390 宽实测会挡掉半颗）。
          Positioned(
            right: 14,
            bottom: 34,
            child: _orb(),
          ),
        ],
      ),
    );
  }

  Widget _header() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 10, 10),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: _accent.withOpacity(0.10)),
        ),
      ),
      child: Row(
        children: [
          _orbGlyph(size: 34),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  '小星',
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: AppTokens.textPrimary,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  widget.kidMode
                      ? '说一句，我帮你记'
                      : '聊着聊着，就能定下一个目标',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppTokens.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (!widget.kidMode && _children.isNotEmpty)
            PopupMenuButton<Map<String, dynamic>>(
              tooltip: '给谁定',
              onSelected: (c) => setState(() {
                if (c['id'] == null) {
                  _subjectType = 'user';
                  _subjectId = null;
                } else {
                  _subjectType = 'child';
                  _subjectId = Safe.asInt(c['id']);
                }
                _draft = null;
              }),
              itemBuilder: (_) => [
                CheckedPopupMenuItem(
                  value: const {'id': null},
                  checked: _subjectType == 'user',
                  child: const Text('给我自己'),
                ),
                ..._children.map((c) => CheckedPopupMenuItem(
                      value: c,
                      checked: _subjectType == 'child' &&
                          _subjectId == Safe.asInt(c['id']),
                      child: Text('给${Safe.str(c['name'], '孩子')}'),
                    )),
              ],
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: _accent.withOpacity(0.10),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _subjectLabel(),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: _accent,
                      ),
                    ),
                    Icon(Icons.expand_more_rounded, size: 15, color: _accent),
                  ],
                ),
              ),
            ),
          const SizedBox(width: 4),
          IconButton(
            tooltip: '关掉',
            splashRadius: 20,
            icon: const Icon(Icons.close_rounded,
                size: 20, color: AppTokens.textSecondary),
            onPressed: () => Get.back(result: _applied),
          ),
        ],
      ),
    );
  }

  String _subjectLabel() {
    if (_subjectType != 'child') return '给我自己';
    for (final c in _children) {
      if (Safe.asInt(c['id']) == _subjectId) return '给${Safe.str(c['name'], '孩子')}';
    }
    return widget.childName != null ? '给${widget.childName}' : '给孩子';
  }

  Widget _messageList() {
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
      itemCount: _turns.length + (_sending ? 1 : 0),
      itemBuilder: (context, index) {
        if (index >= _turns.length) return _typing();
        final turn = _turns[index];
        return _bubble(turn);
      },
    );
  }

  Widget _bubble(_Turn turn) {
    final mine = turn.role == 'me';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        mainAxisAlignment:
            mine ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!mine) ...[
            _orbGlyph(size: 26),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
              decoration: BoxDecoration(
                color: mine ? _accent : AppTokens.softBg,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(16),
                  topRight: const Radius.circular(16),
                  bottomLeft: Radius.circular(mine ? 16 : 4),
                  bottomRight: Radius.circular(mine ? 4 : 16),
                ),
              ),
              child: Text(
                turn.text,
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.5,
                  color: mine ? Colors.white : AppTokens.textPrimary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _typing() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          _orbGlyph(size: 26),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: AppTokens.softBg,
              borderRadius: BorderRadius.circular(16),
            ),
            child: AnimatedBuilder(
              animation: _breath,
              builder: (context, _) => Row(
                mainAxisSize: MainAxisSize.min,
                children: List.generate(3, (i) {
                  final t = (_breath.value + i * 0.22) % 1;
                  final scale = 0.6 + (1 - (t - 0.5).abs() * 2) * 0.4;
                  return Container(
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: _accent.withOpacity(0.35 + 0.45 * scale),
                      shape: BoxShape.circle,
                    ),
                  );
                }),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _orbGlyph({double size = 40}) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: widget.kidMode
              ? const [Color(0xFFFFC46B), AppTokens.kidPink]
              : const [AppTokens.primary, Color(0xFF7B6BFF)],
        ),
      ),
      alignment: Alignment.center,
      child: Icon(
        Icons.auto_awesome_rounded,
        size: size * 0.52,
        color: Colors.white,
      ),
    );
  }

  /// 草案卡：界面里唯一「会写库」的东西，所以按钮文案必须是「就想这么定」。
  Widget _draftCard(Map<String, dynamic> d) {
    final pending = _subjectType == 'child';
    final target = Safe.asInt(d['daily_target'], 1);
    final unit = Safe.str(d['unit'], '次');
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 2, 14, 8),
      padding: const EdgeInsets.fromLTRB(13, 11, 13, 11),
      decoration: BoxDecoration(
        color: widget.kidMode ? Colors.white : AppTokens.softBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _accent.withOpacity(0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.flag_rounded, size: 14, color: _accent),
              const SizedBox(width: 5),
              Text(
                '草案 · 还没生效',
                style: TextStyle(fontSize: 11, color: _accent),
              ),
              const Spacer(),
              Text(
                pending ? '要${widget.childName ?? '他'}点头' : '你点了就生效',
                style: const TextStyle(
                    fontSize: 10.5, color: AppTokens.textSecondary),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            Safe.str(d['title'], '一个目标'),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: AppTokens.textPrimary,
            ),
          ),
          const SizedBox(height: 5),
          Wrap(
            spacing: 6,
            runSpacing: 5,
            children: [
              _fact('每天 $target$unit'),
              _fact('${Safe.asInt(d['period_days'], 7)} 天'),
              if (Safe.asInt(d['reward_score']) > 0)
                _fact('${Safe.asInt(d['reward_score'])} 颗星'),
            ],
          ),
          if (Safe.str(d['first_step']).isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              '今天：${Safe.str(d['first_step'])}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                height: 1.4,
                color: AppTokens.textSecondary,
              ),
            ),
          ],
          const SizedBox(height: 9),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 38,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: _accent,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      textStyle: const TextStyle(
                          fontSize: 13.5, fontWeight: FontWeight.w700),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11),
                      ),
                    ),
                    onPressed: _committing ? null : _commit,
                    child: Text(
                      _committing
                          ? '正在建…'
                          : (pending ? '发给他确认' : '就这么定'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              TextButton(
                onPressed: _committing
                    ? null
                    : () => setState(() => _draft = null),
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 38),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                child: const Text('再看看', style: TextStyle(fontSize: 13)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _fact(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: _accent.withOpacity(0.10),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 11, color: _accent),
      ),
    );
  }

  Widget _composer() {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 10, 10),
      decoration: BoxDecoration(
        color: widget.kidMode ? AppTokens.kidBg : Colors.white,
        border: Border(top: BorderSide(color: _accent.withOpacity(0.08))),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          SizedBox(
            width: 42,
            height: 42,
            child: Material(
              color: _listening
                  ? _accent.withOpacity(0.16)
                  : AppTokens.softBg,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: _sending ? null : _toggleVoice,
                child: Icon(
                  _listening ? Icons.graphic_eq_rounded : Icons.mic_none_rounded,
                  size: 20,
                  color: _listening ? _accent : const Color(0xFF8A90A2),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _input,
              minLines: 1,
              maxLines: 4,
              textInputAction: TextInputAction.send,
              onSubmitted: _send,
              onTapOutside: (_) =>
                  FocusManager.instance.primaryFocus?.unfocus(),
              style: const TextStyle(fontSize: 14),
              decoration: InputDecoration(
                hintText: _listening
                    ? '在听…说一句'
                    : (widget.kidMode ? '打字也行' : '说点什么…'),
                hintStyle: const TextStyle(
                    fontSize: 13.5, color: Color(0xFF9AA0B0)),
                filled: true,
                fillColor: AppTokens.softBg,
                isDense: true,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: _accent, width: 1.2),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 42,
            height: 42,
            child: Material(
              color: _sending ? _accent.withOpacity(0.4) : _accent,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: _sending ? null : () => _send(_input.text),
                child: const Icon(Icons.arrow_upward_rounded,
                    size: 20, color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 收起键：就在原来那颗星的位置，按下去气泡收起来、主页原样露出来。
  Widget _orb() {
    return GestureDetector(
      onTap: () => Get.back(result: _applied),
      child: Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: widget.kidMode
                ? const [Color(0xFFFFC46B), AppTokens.kidPink]
                : const [AppTokens.primary, Color(0xFF7B6BFF)],
          ),
          boxShadow: [
            BoxShadow(
              color: _accent.withOpacity(0.36),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: const Icon(Icons.keyboard_arrow_down_rounded,
            color: Colors.white, size: 28),
      ),
    );
  }
}

/// 首页右下角的常驻入口。不占布局高度，也不拦截滑动。
class StarBubbleFab extends StatelessWidget {
  final VoidCallback onOpen;
  const StarBubbleFab({super.key, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onOpen,
      child: Container(
        width: 58,
        height: 58,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppTokens.primary, Color(0xFF7B6BFF)],
          ),
          boxShadow: [
            BoxShadow(
              color: AppTokens.primary.withOpacity(0.34),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: const Icon(Icons.auto_awesome_rounded,
            color: Colors.white, size: 26),
      ),
    );
  }
}
