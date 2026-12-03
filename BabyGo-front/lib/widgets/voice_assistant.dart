import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

import 'package:babygo_front/controllers/tomato_controller.dart';
import 'package:babygo_front/routes/app_nav.dart';
import 'package:babygo_front/routes/app_routes.dart';
import 'package:babygo_front/services/api_service.dart';
import 'package:babygo_front/theme/app_theme.dart';

/// 打开「小星」语音助手（独立页面，避免弹层遮挡与手势冲突）。
///
/// 返回 true 表示已经成功写入了一条记录，调用方据此刷新数据。
Future<bool?> openVoiceAssistant({
  required bool kidMode,
  int? childId,
}) {
  return Get.toNamed<bool>(
        '/assistant',
        parameters: {
          'kid': kidMode ? '1' : '0',
          if (childId != null) 'child_id': childId.toString(),
        },
      ) ??
      Future<bool?>.value(null);
}

enum _Stage { intro, listening, thinking, confirm, done, error }

class VoiceAssistantView extends StatefulWidget {
  final bool kidMode;
  final int? childId;
  final VoidCallback? onApplied;

  const VoiceAssistantView({
    super.key,
    required this.kidMode,
    this.childId,
    this.onApplied,
  });

  @override
  State<VoiceAssistantView> createState() => _VoiceAssistantViewState();
}

class _VoiceAssistantViewState extends State<VoiceAssistantView>
    with SingleTickerProviderStateMixin {
  final ApiService _api = Get.find();
  final SpeechToText _speech = SpeechToText();
  final TextEditingController _manualCtrl = TextEditingController();

  late final AnimationController _pulseController;
  _Stage _stage = _Stage.intro;
  String _heard = '';
  String _error = '';
  Map<String, dynamic>? _result;
  List<dynamic> _suggestions = [];
  String _memoryTip = '';
  int _appliedCount = 0;
  int _skippedCount = 0;
  bool _speechTried = false;
  bool _speechReady = false;
  bool _applying = false;
  bool _applied = false;
  bool _pendingFocus = false;

  Color get _accent =>
      widget.kidMode ? AppTokens.kidPrimary : AppTokens.primary;
  Color get _bg => widget.kidMode ? AppTokens.kidBg : Colors.white;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
    _loadSuggestions();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _manualCtrl.dispose();
    _speech.stop();
    super.dispose();
  }

  Future<void> _loadSuggestions() async {
    try {
      final data = await _api.assistantSuggestionsRaw(
        childId: widget.childId,
        role: widget.kidMode ? 'kid' : 'parent',
      );
      final items = data['items'];
      final tip = (data['tip'] ?? '').toString();
      if (mounted) {
        setState(() {
          _suggestions = items is List ? items : [];
          _memoryTip = tip;
        });
      }
    } catch (_) {}
  }

  Future<void> _startListening() async {
    setState(() {
      _stage = _Stage.listening;
      _heard = '';
      _error = '';
    });

    if (!_speechTried) {
      _speechTried = true;
      try {
        _speechReady = await _speech.initialize(
          onError: (e) {
            if (!mounted) return;
            setState(() {
              _error = '没听清，可以再试一次，或者直接打字';
              _stage = _Stage.intro;
            });
          },
          onStatus: (s) {
            if (!mounted) return;
            if (s == 'done' || s == 'notListening') {
              if (_stage == _Stage.listening && _heard.isEmpty) {
                setState(() => _stage = _Stage.intro);
              }
            }
          },
        );
      } catch (_) {
        _speechReady = false;
      }
    }

    if (!_speechReady) {
      setState(() {
        _stage = _Stage.intro;
        _error = '当前环境用不了麦克风，打字说也可以';
      });
      return;
    }

    try {
      await _speech.listen(
        onResult: _onSpeechResult,
        localeId: 'zh-CN',
        listenFor: const Duration(seconds: 15),
        pauseFor: const Duration(seconds: 3),
      );
    } catch (_) {
      setState(() {
        _stage = _Stage.intro;
        _error = '麦克风启动失败，打字说也可以';
      });
    }
  }

  void _onSpeechResult(SpeechRecognitionResult result) {
    if (!mounted) return;
    setState(() => _heard = result.recognizedWords.trim());
    if (result.finalResult && _heard.isNotEmpty) {
      _submit(_heard);
    }
  }

  Future<void> _submit(String text) async {
    final content = text.trim();
    if (content.isEmpty) return;
    await _speech.stop();
    setState(() {
      _stage = _Stage.thinking;
      _heard = content;
      _error = '';
    });

    try {
      final data = await _api.assistantParse(
        content,
        childId: widget.childId,
        role: widget.kidMode ? 'kid' : 'parent',
      );
      if (!mounted) return;
      setState(() {
        _result = data;
        _stage = _Stage.confirm;
      });
      // 发完就清空，避免下次「再来一次」把旧文字拼在一起
      _manualCtrl.clear();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _errorText(e);
        _stage = _Stage.error;
      });
    }
  }

  Future<void> _apply() async {
    final data = _result ?? const <String, dynamic>{};
    final rawList = (data['actions'] as List?) ?? const [];
    final actions = rawList
        .whereType<Map>()
        .map((e) => e.cast<String, dynamic>())
        .toList();
    if (actions.isEmpty) {
      final single = (data['action'] as Map?)?.cast<String, dynamic>();
      if (single != null) actions.add(single);
    }
    // 后端已按每日上限自查过，做不了的步骤直接跳过，不打断能做的
    final runnable =
        actions.where((a) => a['can_execute'] != false).toList();
    final skipped = actions.length - runnable.length;
    if (runnable.isEmpty || _applying) {
      if (runnable.isEmpty && !_applying) {
        setState(() {
          _error = '这件事今天做不了，换一件试试吧';
          _stage = _Stage.error;
        });
      }
      return;
    }

    setState(() {
      _applying = true;
      _stage = _Stage.thinking;
    });

    var done = 0;
    String? failure;
    for (final action in runnable) {
      try {
        await _executeAction(action);
        done++;
      } catch (e) {
        failure = _errorText(e);
        break;
      }
    }

    if (!mounted) return;

    if (failure != null) {
      setState(() {
        _error = done > 0
            ? '已完成 $done 件，还有一件没成功：$failure'
            : failure!;
        _stage = _Stage.error;
        _applying = false;
        _applied = done > 0;
        _appliedCount = done;
      });
      return;
    }

    // 记住这次做了什么，「再来一次」可以直接复用
    _api.assistantRemember(
      (data['subtitle'] ?? data['title'] ?? _heard).toString(),
    );

    if (_pendingFocus) {
      _applied = true;
      _applying = false;
      Get.offNamed(widget.kidMode ? AppRoutes.KID_TOMATO : AppRoutes.TOMATO);
      return;
    }

    setState(() {
      _stage = _Stage.done;
      _applying = false;
      _applied = true;
      _appliedCount = done;
      _skippedCount = skipped;
    });
  }

  Future<void> _executeAction(Map<String, dynamic> action) async {
    switch (action['type']) {
      case 'check_in':
        await _api.createCheckRecord({
          'child_id': action['child_id'],
          if (action['task_id'] != null) 'task_id': action['task_id'],
          'check_type': action['check_type'] ?? 'homework',
          if ((action['content'] ?? '').toString().isNotEmpty)
            'content': action['content'],
        });
        break;
      case 'adjust_score':
        await _api.adjustScore(
          (action['child_id'] as num).toInt(),
          (action['delta'] as num).toDouble(),
          (action['reason'] ?? '语音调整').toString(),
        );
        break;
      case 'exchange_reward':
        await _api.createExchange(
          (action['child_id'] as num).toInt(),
          (action['reward_id'] as num).toInt(),
        );
        break;
      case 'start_tomato':
        final minutes = (action['minutes'] as num?)?.toInt() ?? 25;
        final childId = (action['child_id'] as num).toInt();
        final tomato = Get.find<TomatoController>();
        var ok = await tomato.startTomato(childId, null, minutes, 'app');
        if (!ok) {
          // 可能已经有进行中的专注，接着进入倒计时页
          await tomato.fetchTomatoStatus(childId);
          ok = tomato.isRunning.value;
        }
        if (!ok) {
          throw Exception('专注没有开始，请稍后再试');
        }
        _pendingFocus = true;
        break;
      default:
        break;
    }
  }

  String _errorText(Object e) {
    try {
      final dynamic err = e;
      final data = err.response?.data;
      if (data is Map && data['detail'] != null) {
        return data['detail'].toString();
      }
    } catch (_) {}
    return '出了点小问题，再试一次吧';
  }

  /// 关闭面板：能退就退一页并带回是否写入；栈为空（深链/刷新）则回各自首页。
  void _close() {
    if (AppNav.canPop()) {
      Get.back(result: _applied);
      return;
    }
    AppNav.goHome(kidMode: widget.kidMode);
  }

  void _reset() {
    setState(() {
      _stage = _Stage.intro;
      _heard = '';
      _result = null;
      _error = '';
      _applying = false;
      _pendingFocus = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.kidMode ? '小星' : '小星 · 一句话记录';
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        leading: IconButton(
          tooltip: '返回',
          splashRadius: 22,
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              size: 19, color: Colors.white),
          onPressed: _close,
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        backgroundColor: _accent,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) {
                  return SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: (box.maxHeight - 24).clamp(0, 9999),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _header(),
                          const SizedBox(height: 14),
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 220),
                            child: KeyedSubtree(
                              key: ValueKey(_stage),
                              child: _stageBody(),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            _composer(context),
          ],
        ),
      ),
    );
  }

  /// 底部常驻输入栏：手机上永远是「输入框 + 发送」，不靠切换。
  ///
  /// 注意：Scaffold 已经按键盘高度压缩过 body，这里**不能**再加
  /// `viewInsets.bottom`，否则会多出一整个键盘高度的空白（就是「两个键盘」）。
  Widget _composer(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: _accent.withOpacity(0.12))),
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _manualCtrl,
              textInputAction: TextInputAction.send,
              onSubmitted: _submit,
              onTapOutside: (_) =>
                  FocusManager.instance.primaryFocus?.unfocus(),
              style: const TextStyle(fontSize: 15),
              decoration: InputDecoration(
                hintText: widget.kidMode ? '也可以打字告诉我' : '例如：我作业写完啦',
                hintStyle:
                    const TextStyle(fontSize: 14, color: Color(0xFF9AA0B0)),
                prefixIcon: const Icon(Icons.edit_rounded,
                    size: 18, color: Color(0xFF9AA0B0)),
                filled: true,
                fillColor: const Color(0xFFF4F5FA),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 15),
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
                  borderSide: BorderSide(color: _accent, width: 1.4),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 96,
            height: 48,
            child: ElevatedButton(
              onPressed: _applying ? null : () => _submit(_manualCtrl.text),
              style: ElevatedButton.styleFrom(
                backgroundColor: _accent,
                foregroundColor: Colors.white,
                elevation: 0,
                minimumSize: const Size(0, 48),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: const EdgeInsets.symmetric(horizontal: 18),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: const Text(
                '发送',
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _header() {
    final title = widget.kidMode ? '小星在听你说' : '小星 · 一句话记录';
    final subtitle = widget.kidMode ? '告诉我你做了什么，我帮你记星星' : '说一句，我帮你记下来，确认后才生效';
    return Column(
      children: [
        Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _accent.withOpacity(0.14),
              ),
              child: Icon(
                widget.kidMode
                    ? Icons.auto_awesome_rounded
                    : Icons.graphic_eq_rounded,
                color: _accent,
                size: 21,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                      color: AppTokens.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 12,
                      height: 1.4,
                      color: AppTokens.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _stageBody() {
    switch (_stage) {
      case _Stage.intro:
        return _introBody();
      case _Stage.listening:
        return _listeningBody();
      case _Stage.thinking:
        return _thinkingBody();
      case _Stage.confirm:
        return _confirmBody();
      case _Stage.done:
        return _doneBody();
      case _Stage.error:
        return _errorBody();
    }
  }

  Widget _micButton({required bool active}) {
    final size = widget.kidMode ? 112.0 : 92.0;
    return GestureDetector(
      onTap:
          _stage == _Stage.listening ? () => _speech.stop() : _startListening,
      child: AnimatedBuilder(
        animation: _pulseController,
        builder: (context, child) {
          final scale = 1 + (_pulseController.value * 0.06);
          return Stack(
            alignment: Alignment.center,
            children: [
              if (active)
                Container(
                  width: size * scale + 26,
                  height: size * scale + 26,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _accent.withOpacity(0.12),
                  ),
                ),
              Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: widget.kidMode
                        ? const [Color(0xFFFFB74D), Color(0xFFF5576C)]
                        : [AppTokens.primary, const Color(0xFF7B6BFF)],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: _accent.withOpacity(0.35),
                      blurRadius: 22,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: Icon(
                  active ? Icons.graphic_eq_rounded : Icons.mic_rounded,
                  color: Colors.white,
                  size: widget.kidMode ? 46 : 38,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _introBody() {
    return Column(
      children: [
        _micButton(active: false),
        const SizedBox(height: 12),
        Text(
          widget.kidMode ? '点一下，然后大声说出来' : '点一下麦克风，说一句话',
          style: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: AppTokens.textPrimary,
          ),
        ),
        if (_error.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            _error,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: AppTokens.danger),
          ),
        ],
        if (_memoryTip.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: _accent.withOpacity(0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.history_rounded, size: 14, color: _accent),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    _memoryTip,
                    style: TextStyle(
                      fontSize: 11.5,
                      height: 1.4,
                      color: _accent,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        _suggestionWrap(),
      ],
    );
  }

  Widget _suggestionWrap() {
    if (_suggestions.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: WrapAlignment.center,
      children: _suggestions.take(4).map((raw) {
        final item = (raw as Map).cast<String, dynamic>();
        final text = (item['text'] ?? '').toString();
        if (text.isEmpty) return const SizedBox.shrink();
        return GestureDetector(
          onTap: () {
            _manualCtrl.text = text;
            _submit(text);
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(99),
              border: Border.all(color: _accent.withOpacity(0.22)),
            ),
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12.5,
                color: AppTokens.textPrimary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _listeningBody() {
    return Column(
      children: [
        _micButton(active: true),
        const SizedBox(height: 14),
        Text(
          _heard.isEmpty ? '我在听…' : '“$_heard”',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: _heard.isEmpty ? 14 : 16,
            fontWeight: _heard.isEmpty ? FontWeight.w500 : FontWeight.w700,
            height: 1.5,
            color: _heard.isEmpty
                ? AppTokens.textSecondary
                : AppTokens.textPrimary,
          ),
        ),
        const SizedBox(height: 10),
        TextButton(
          onPressed: () {
            _speech.stop();
            setState(() => _stage = _Stage.intro);
          },
          child: const Text('不说了', style: TextStyle(fontSize: 13)),
        ),
      ],
    );
  }

  Widget _thinkingBody() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 26),
      child: Column(
        children: [
          SizedBox(
            width: 30,
            height: 30,
            child: CircularProgressIndicator(strokeWidth: 2.6, color: _accent),
          ),
          const SizedBox(height: 14),
          Text(
            _applying ? '正在记下来…' : '小星在想你说的话…',
            style: const TextStyle(
              fontSize: 13.5,
              color: AppTokens.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _confirmBody() {
    final data = _result ?? const <String, dynamic>{};
    final title = (data['title'] ?? '').toString();
    final subtitle = (data['subtitle'] ?? '').toString();
    final scoreText = (data['score_text'] ?? '').toString();
    final say = (data['say'] ?? '').toString();
    final hint = (data['hint'] ?? '').toString();
    final canExecute = data['can_execute'] == true;
    final intent = (data['intent'] ?? '').toString();
    final isQuery = intent == 'query_today';
    final steps = ((data['steps'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => e.cast<String, dynamic>())
        .toList();
    final isMulti = steps.length > 1;
    final correction = (data['correction'] as Map?)?.cast<String, dynamic>();

    return Column(
      children: [
        if (say.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              say,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14.5,
                height: 1.5,
                fontWeight: FontWeight.w600,
                color: AppTokens.textPrimary,
              ),
            ),
          ),
        if (isMulti)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: _accent.withOpacity(0.18)),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x0F1B2559),
                  blurRadius: 16,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              children: [
                for (var i = 0; i < steps.length; i++) ...[
                  if (i > 0)
                    Divider(
                      height: 1,
                      indent: 16,
                      endIndent: 16,
                      color: const Color(0xFFF0F1F6),
                    ),
                  _stepRow(steps[i]),
                ],
              ],
            ),
          )
        else
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: _accent.withOpacity(0.18)),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x0F1B2559),
                  blurRadius: 16,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: _accent.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(_intentIcon(intent), color: _accent, size: 23),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppTokens.textPrimary,
                        ),
                      ),
                      if (subtitle.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          subtitle,
                          style: const TextStyle(
                            fontSize: 12.5,
                            height: 1.4,
                            color: AppTokens.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (scoreText.isNotEmpty)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF7E2),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      scoreText,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFFB87700),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        if (correction != null) ...[
          const SizedBox(height: 10),
          Text(
            '已记住：以后说「${correction['from']}」就按「${correction['to']}」处理',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: _accent),
          ),
        ],
        if (hint.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            hint,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              color: canExecute ? AppTokens.textSecondary : AppTokens.danger,
            ),
          ),
        ],
        if (!isQuery && intent != 'unknown') ...[
          const SizedBox(height: 8),
          Text(
            '说错了可以直接回我：不是阅读，是练琴',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11.5,
              color: AppTokens.textSecondary.withOpacity(0.75),
            ),
          ),
        ],
        const SizedBox(height: 14),
        if (isQuery)
          _primaryButton('知道啦', _close)
        else ...[
          Builder(builder: (context) {
            final runnable =
                steps.where((s) => s['can_execute'] == true).length;
            final canRunAny = canExecute || (isMulti && runnable > 0);
            final label = !canRunAny
                ? '换个说法'
                : isMulti
                    ? (runnable == steps.length
                        ? '一起记下这 $runnable 件事'
                        : '只记下能做的 $runnable 件')
                    : '确认，按这个做';
            return _primaryButton(
              label,
              canRunAny ? _apply : _reset,
              enabled: true,
            );
          }),
          const SizedBox(height: 6),
          TextButton(
            onPressed: _reset,
            child: const Text('再说一次', style: TextStyle(fontSize: 13)),
          ),
        ],
      ],
    );
  }

  Widget _stepRow(Map<String, dynamic> step) {
    final scoreText = (step['score_text'] ?? '').toString();
    final ok = step['can_execute'] == true;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 11, 14, 11),
      child: Row(
        children: [
          Icon(
            ok ? Icons.check_circle_rounded : Icons.error_outline_rounded,
            size: 18,
            color: ok ? AppTokens.success : AppTokens.danger,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  (step['title'] ?? '').toString(),
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: AppTokens.textPrimary,
                  ),
                ),
                if ((step['subtitle'] ?? '').toString().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    (step['subtitle'] ?? '').toString(),
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppTokens.textSecondary,
                    ),
                  ),
                ],
                if ((step['hint'] ?? '').toString().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    (step['hint'] ?? '').toString(),
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppTokens.danger,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (scoreText.isNotEmpty)
            Text(
              scoreText,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: Color(0xFFB87700),
              ),
            ),
        ],
      ),
    );
  }

  IconData _intentIcon(String intent) {
    switch (intent) {
      case 'check_in':
        return Icons.check_circle_outline_rounded;
      case 'adjust_score':
        return Icons.stars_rounded;
      case 'exchange_reward':
        return Icons.redeem_rounded;
      case 'start_tomato':
        return Icons.timer_outlined;
      case 'query_today':
        return Icons.insights_rounded;
      default:
        return Icons.chat_bubble_outline_rounded;
    }
  }

  Widget _doneBody() {
    return Column(
      children: [
        Container(
          width: 84,
          height: 84,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: Color(0xFFEAF8F0),
          ),
          child: const Icon(Icons.check_rounded,
              size: 44, color: AppTokens.success),
        ),
        const SizedBox(height: 14),
        Text(
          _appliedCount > 1 ? '这 ${_appliedCount} 件都记好啦！' : '记好啦！',
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: AppTokens.textPrimary,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          _skippedCount > 0
              ? '另外 $_skippedCount 件今天做不了，明天再来'
              : (widget.kidMode ? '已经记下来啦，你真棒' : '确认完成，已经同步给孩子了'),
          style: const TextStyle(
            fontSize: 12.5,
            color: AppTokens.textSecondary,
          ),
        ),
        const SizedBox(height: 18),
        _primaryButton('完成', _close),
      ],
    );
  }

  Widget _errorBody() {
    return Column(
      children: [
        Container(
          width: 72,
          height: 72,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: Color(0xFFFDECEC),
          ),
          child: const Icon(Icons.sentiment_dissatisfied_rounded,
              size: 36, color: AppTokens.danger),
        ),
        const SizedBox(height: 12),
        Text(
          _error,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 13.5,
            height: 1.5,
            color: AppTokens.textPrimary,
          ),
        ),
        const SizedBox(height: 16),
        _primaryButton('再试一次', _reset),
      ],
    );
  }

  Widget _primaryButton(String text, VoidCallback onTap,
      {bool enabled = true}) {
    return SizedBox(
      width: double.infinity,
      height: 50,
      child: ElevatedButton(
        onPressed: enabled ? onTap : null,
        style: ElevatedButton.styleFrom(
          backgroundColor: _accent,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
        ),
        child: Text(
          text,
          style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}
