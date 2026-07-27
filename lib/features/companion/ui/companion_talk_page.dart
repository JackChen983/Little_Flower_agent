// 自由对话页面：用语音输入、语音播报和轻量 2D 角色承载陪伴模式。
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../../app/theme.dart';
import '../../chat/application/chat_controller.dart';
import '../../chat/domain/chat_mode.dart';
import '../../chat/domain/message.dart';
import '../../settings/application/settings_provider.dart';

class CompanionTalkPage extends ConsumerStatefulWidget {
  const CompanionTalkPage({super.key});

  @override
  ConsumerState<CompanionTalkPage> createState() => _CompanionTalkPageState();
}

class _CompanionTalkPageState extends ConsumerState<CompanionTalkPage> {
  static const _voiceNameKey = 'companion_tts_voice_name';
  static const _voiceLocaleKey = 'companion_tts_voice_locale';

  final SpeechToText _speech = SpeechToText();
  final FlutterTts _tts = FlutterTts();
  final TextEditingController _textController = TextEditingController();
  final FocusNode _focusNode = FocusNode();

  bool _speechReady = false;
  bool _isListening = false;
  bool _isSpeaking = false;
  bool _isBootstrappingSpeech = false;
  List<_TtsVoice> _voices = const [];
  _TtsVoice? _selectedVoice;
  String _draftText = '';
  String _statusText = '点麦克风，和我说句话';
  String? _lastSpokenMessageId;

  @override
  void initState() {
    super.initState();
    unawaited(_configureTts());
  }

  @override
  void dispose() {
    _textController.dispose();
    _focusNode.dispose();
    unawaited(_speech.stop());
    unawaited(_tts.stop());
    super.dispose();
  }

  Future<void> _configureTts() async {
    await _tts.setLanguage('zh-CN');
    await _tts.setSpeechRate(0.48);
    await _tts.setPitch(1.05);
    await _tts.awaitSpeakCompletion(false);
    await _loadTtsVoices();
    _tts.setStartHandler(() {
      if (mounted) {
        setState(() {
          _isSpeaking = true;
          _statusText = '我在回应你';
        });
      }
    });
    _tts.setCompletionHandler(() {
      if (mounted) {
        setState(() {
          _isSpeaking = false;
          _statusText = '我听着呢';
        });
      }
    });
    _tts.setCancelHandler(() {
      if (mounted) {
        setState(() {
          _isSpeaking = false;
        });
      }
    });
    _tts.setErrorHandler((_) {
      if (mounted) {
        setState(() {
          _isSpeaking = false;
          _statusText = '这次播报没成功，可以继续打字或再说一次';
        });
      }
    });
  }

  Future<void> _loadTtsVoices() async {
    final rawVoices = await _tts.getVoices;
    final voices = <_TtsVoice>[];
    if (rawVoices is List) {
      for (final item in rawVoices) {
        if (item is Map) {
          final name = '${item['name'] ?? ''}'.trim();
          final locale = '${item['locale'] ?? item['language'] ?? ''}'.trim();
          if (name.isEmpty) {
            continue;
          }
          voices.add(_TtsVoice(name: name, locale: locale));
        }
      }
    }

    final uniqueVoices = <String, _TtsVoice>{};
    for (final voice in voices) {
      uniqueVoices['${voice.name}|${voice.locale}'] = voice;
    }
    final sortedVoices = uniqueVoices.values.toList()
      ..sort((left, right) {
        final leftZh = left.isChinese ? 0 : 1;
        final rightZh = right.isChinese ? 0 : 1;
        if (leftZh != rightZh) {
          return leftZh.compareTo(rightZh);
        }
        return left.label.compareTo(right.label);
      });

    final prefs = await SharedPreferences.getInstance();
    final savedName = prefs.getString(_voiceNameKey);
    final savedLocale = prefs.getString(_voiceLocaleKey);
    final savedVoice = sortedVoices.cast<_TtsVoice?>().firstWhere(
      (voice) => voice?.name == savedName && voice?.locale == savedLocale,
      orElse: () => null,
    );
    final fallbackVoice = sortedVoices.cast<_TtsVoice?>().firstWhere(
      (voice) => voice?.isChinese == true,
      orElse: () => sortedVoices.isEmpty ? null : sortedVoices.first,
    );
    final selectedVoice = savedVoice ?? fallbackVoice;
    if (selectedVoice != null) {
      await _applyVoice(selectedVoice, persist: false);
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _voices = sortedVoices;
      _selectedVoice = selectedVoice;
    });
  }

  Future<void> _applyVoice(_TtsVoice voice, {bool persist = true}) async {
    final payload = <String, String>{'name': voice.name};
    if (voice.locale.isNotEmpty) {
      payload['locale'] = voice.locale;
    }
    await _tts.setVoice(payload);
    if (persist) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_voiceNameKey, voice.name);
      await prefs.setString(_voiceLocaleKey, voice.locale);
    }
  }

  Future<void> _showVoiceSheet() async {
    if (_voices.isEmpty) {
      await _loadTtsVoices();
    }
    if (!mounted) {
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (bottomSheetContext) {
        return _VoiceSheet(
          voices: _voices,
          selectedVoice: _selectedVoice,
          onSelected: (voice) async {
            Navigator.of(bottomSheetContext).pop();
            await _applyVoice(voice);
            if (!mounted) {
              return;
            }
            setState(() {
              _selectedVoice = voice;
              _statusText = '音色已切换';
            });
          },
        );
      },
    );
  }

  Future<bool> _ensureSpeechReady() async {
    if (_speechReady) {
      return true;
    }
    if (_isBootstrappingSpeech) {
      return false;
    }
    setState(() {
      _isBootstrappingSpeech = true;
      _statusText = '正在准备麦克风';
    });
    final available = await _speech.initialize(
      onStatus: _handleSpeechStatus,
      onError: _handleSpeechError,
    );
    if (!mounted) {
      return false;
    }
    setState(() {
      _speechReady = available;
      _isBootstrappingSpeech = false;
      _statusText = available ? '麦克风准备好了' : '没有拿到录音权限';
    });
    return available;
  }

  void _handleSpeechStatus(String status) {
    if (!mounted) {
      return;
    }
    final listening = status == 'listening';
    setState(() {
      _isListening = listening;
      if (status == 'done' || status == 'notListening') {
        _statusText = _draftText.trim().isEmpty ? '我听着呢' : '识别好了，可以发送';
      }
    });
  }

  void _handleSpeechError(SpeechRecognitionError error) {
    if (!mounted) {
      return;
    }
    setState(() {
      _isListening = false;
      _statusText = error.permanent ? '语音权限或系统识别不可用' : '刚才没听清，可以再说一次';
    });
  }

  Future<void> _toggleListening() async {
    if (_isListening) {
      await _speech.stop();
      if (!mounted) {
        return;
      }
      setState(() {
        _isListening = false;
        _statusText = _draftText.trim().isEmpty ? '我听着呢' : '识别好了，可以发送';
      });
      return;
    }

    FocusScope.of(context).unfocus();
    await _tts.stop();
    if (!await _ensureSpeechReady()) {
      return;
    }
    setState(() {
      _draftText = '';
      _textController.clear();
      _isListening = true;
      _isSpeaking = false;
      _statusText = '我在听';
    });
    await _speech.listen(
      listenOptions: SpeechListenOptions(
        localeId: 'zh_CN',
        listenMode: ListenMode.confirmation,
        partialResults: true,
      ),
      onResult: (result) {
        if (!mounted) {
          return;
        }
        setState(() {
          _draftText = result.recognizedWords;
          _textController.text = _draftText;
          _textController.selection = TextSelection.collapsed(
            offset: _textController.text.length,
          );
        });
      },
    );
  }

  Future<void> _sendDraft() async {
    final text = _textController.text.trim();
    if (text.isEmpty) {
      return;
    }
    FocusScope.of(context).unfocus();
    await _speech.stop();
    await _tts.stop();
    if (!mounted) {
      return;
    }
    setState(() {
      _isListening = false;
      _isSpeaking = false;
      _draftText = '';
      _statusText = '我在想怎么回应你';
    });
    _textController.clear();
    ref.read(chatControllerProvider.notifier).selectMode(ChatMode.normal);
    unawaited(ref.read(chatControllerProvider.notifier).sendMessage(text));
  }

  Future<void> _speakLatestReply(ChatState? previous, ChatState next) async {
    if (previous?.isResponding != true || next.isResponding) {
      return;
    }
    final message = next.messages.reversed.cast<Message?>().firstWhere(
      (item) =>
          item != null &&
          !item.isUser &&
          item.status == MessageStatus.done &&
          item.content.trim().isNotEmpty,
      orElse: () => null,
    );
    if (message == null || message.id == _lastSpokenMessageId) {
      return;
    }
    _lastSpokenMessageId = message.id;
    final speechText = _textForSpeech(message.content);
    if (speechText.isEmpty) {
      return;
    }
    await _tts.stop();
    await _tts.speak(speechText);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<ChatState>(chatControllerProvider, _speakLatestReply);

    final palette = AppTheme.colorsOf(context);
    final chatState = ref.watch(chatControllerProvider);
    final profile = ref.watch(companionProfileProvider);
    final companionName = profile?.companionName ?? '晚风';
    final lastUserMessage = chatState.messages.reversed
        .where((message) => message.isUser && message.content.trim().isNotEmpty)
        .cast<Message?>()
        .firstWhere((message) => message != null, orElse: () => null);
    final lastAssistantMessage = chatState.messages.reversed
        .where(
          (message) => !message.isUser && message.content.trim().isNotEmpty,
        )
        .cast<Message?>()
        .firstWhere((message) => message != null, orElse: () => null);
    final busy = chatState.isResponding || _isListening || _isSpeaking;

    return Scaffold(
      backgroundColor: palette.background,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => context.pop(),
                    icon: const Icon(Icons.arrow_back_rounded),
                    tooltip: '返回',
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '$companionName · 自由对话',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _statusText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: palette.textPrimary.withValues(
                                  alpha: 0.62,
                                ),
                              ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: _showVoiceSheet,
                    icon: const Icon(Icons.record_voice_over_rounded),
                    tooltip: '音色',
                  ),
                  IconButton(
                    onPressed: () {
                      setState(() {
                        _lastSpokenMessageId = null;
                        _statusText = '我听着呢';
                      });
                      unawaited(_tts.stop());
                    },
                    icon: const Icon(Icons.volume_off_rounded),
                    tooltip: '停止播报',
                  ),
                ],
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final compact = constraints.maxHeight < 620;
                  return SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(18, 8, 18, compact ? 8 : 18),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight - 26,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _CompanionStage(
                            palette: palette,
                            active: busy,
                            listening: _isListening,
                            speaking: _isSpeaking || chatState.isResponding,
                            compact: compact,
                          ),
                          SizedBox(height: compact ? 14 : 22),
                          _ConversationPeek(
                            title: lastUserMessage == null ? '等你开口' : '你刚刚说',
                            content: _draftText.trim().isNotEmpty
                                ? _draftText
                                : lastUserMessage?.content ??
                                      '可以打字，也可以点下面的麦克风说一句。',
                            icon: Icons.person_outline_rounded,
                          ),
                          const SizedBox(height: 10),
                          _ConversationPeek(
                            title: companionName,
                            content: chatState.isResponding
                                ? '我正在整理回复。'
                                : lastAssistantMessage?.content ??
                                      '我会接住你的话，再慢慢回应你。',
                            icon: Icons.favorite_border_rounded,
                            highlighted: true,
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            _FreeTalkInputDock(
              controller: _textController,
              focusNode: _focusNode,
              busy: chatState.isResponding,
              listening: _isListening,
              bootstrapping: _isBootstrappingSpeech,
              onMicPressed: _toggleListening,
              onSend: _sendDraft,
            ),
          ],
        ),
      ),
    );
  }
}

String _textForSpeech(String text) {
  var result = text
      .replaceAll(RegExp(r'（[^）]*）'), '')
      .replaceAll(RegExp(r'\([^)]*\)'), '')
      .replaceAll(RegExp(r'【[^】]*】'), '')
      .replaceAll(RegExp(r'\[[^\]]*\]'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  result = result.replaceAll(RegExp(r'^[，。！？、…\s]+'), '');
  return result;
}

class _TtsVoice {
  const _TtsVoice({required this.name, required this.locale});

  final String name;
  final String locale;

  bool get isChinese {
    final normalized = locale.toLowerCase();
    return normalized.startsWith('zh') ||
        name.toLowerCase().contains('chinese') ||
        name.contains('中文') ||
        name.contains('普通话');
  }

  String get label => locale.isEmpty ? name : '$name · $locale';
}

class _VoiceSheet extends StatelessWidget {
  const _VoiceSheet({
    required this.voices,
    required this.selectedVoice,
    required this.onSelected,
  });

  final List<_TtsVoice> voices;
  final _TtsVoice? selectedVoice;
  final ValueChanged<_TtsVoice> onSelected;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.colorsOf(context);
    final chineseVoices = voices.where((voice) => voice.isChinese).toList();
    final shownVoices = chineseVoices.isEmpty ? voices : chineseVoices;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '选择音色',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              shownVoices.isEmpty
                  ? '当前系统没有返回可选音色，会使用默认播报。'
                  : '这里显示的是手机/系统内置 TTS 音色，不同设备会不一样。',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: palette.textPrimary.withValues(alpha: 0.66),
              ),
            ),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 360),
              child: shownVoices.isEmpty
                  ? const SizedBox.shrink()
                  : ListView.separated(
                      shrinkWrap: true,
                      itemCount: shownVoices.length,
                      separatorBuilder: (context, index) =>
                          const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final voice = shownVoices[index];
                        final selected =
                            voice.name == selectedVoice?.name &&
                            voice.locale == selectedVoice?.locale;
                        return ListTile(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          tileColor: selected
                              ? palette.primary.withValues(alpha: 0.12)
                              : palette.background,
                          leading: Icon(
                            selected
                                ? Icons.check_circle_rounded
                                : Icons.record_voice_over_rounded,
                            color: selected
                                ? palette.primary
                                : palette.textPrimary.withValues(alpha: 0.62),
                          ),
                          title: Text(
                            voice.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: voice.locale.isEmpty
                              ? null
                              : Text(voice.locale),
                          onTap: () => onSelected(voice),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CompanionStage extends StatefulWidget {
  const _CompanionStage({
    required this.palette,
    required this.active,
    required this.listening,
    required this.speaking,
    required this.compact,
  });

  final AppThemePalette palette;
  final bool active;
  final bool listening;
  final bool speaking;
  final bool compact;

  @override
  State<_CompanionStage> createState() => _CompanionStageState();
}

class _CompanionStageState extends State<_CompanionStage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.compact ? 330.0 : 420.0;
    return SizedBox(
      width: double.infinity,
      height: size,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final t = _controller.value;
          final float = math.sin(t * math.pi * 2) * 7;
          final scale = 1 + math.sin(t * math.pi * 2) * 0.012;
          final mouthHeight = widget.speaking
              ? 5 + math.sin(t * math.pi * 18).abs() * 9
              : 2.5;
          return Stack(
            alignment: Alignment.center,
            children: [
              if (widget.listening)
                for (final radius in [0.52, 0.64, 0.76])
                  Container(
                    width: size * radius,
                    height: size * radius,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: widget.palette.primary.withValues(
                          alpha: 0.12 + math.sin(t * math.pi * 2).abs() * 0.1,
                        ),
                        width: 2,
                      ),
                    ),
                  ),
              Positioned(
                bottom: 2,
                child: Transform.translate(
                  offset: Offset(0, float),
                  child: Transform.scale(
                    scale: scale,
                    child: SizedBox(
                      width: size * 0.86,
                      height: size,
                      child: Image.asset(
                        'assets/companion/anime_companion.png',
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.high,
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: size * 0.49 + float,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 90),
                  width: size * 0.047,
                  height: mouthHeight,
                  decoration: BoxDecoration(
                    color: const Color(0xFF6F405F),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              if (widget.active && !widget.listening)
                Positioned(
                  top: size * 0.08,
                  right: size * 0.18,
                  child: Transform.rotate(
                    angle: math.sin(t * math.pi * 2) * 0.12,
                    child: Icon(
                      Icons.auto_awesome_rounded,
                      size: widget.compact ? 22 : 28,
                      color: widget.palette.primary.withValues(alpha: 0.42),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _ConversationPeek extends StatelessWidget {
  const _ConversationPeek({
    required this.title,
    required this.content,
    required this.icon,
    this.highlighted = false,
  });

  final String title;
  final String content;
  final IconData icon;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.colorsOf(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: highlighted
            ? palette.primary.withValues(alpha: 0.11)
            : Colors.white.withValues(alpha: 0.82),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon,
            size: 18,
            color: palette.textPrimary.withValues(alpha: 0.7),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  content,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    height: 1.45,
                    color: palette.textPrimary.withValues(alpha: 0.78),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FreeTalkInputDock extends StatefulWidget {
  const _FreeTalkInputDock({
    required this.controller,
    required this.focusNode,
    required this.busy,
    required this.listening,
    required this.bootstrapping,
    required this.onMicPressed,
    required this.onSend,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool busy;
  final bool listening;
  final bool bootstrapping;
  final VoidCallback onMicPressed;
  final VoidCallback onSend;

  @override
  State<_FreeTalkInputDock> createState() => _FreeTalkInputDockState();
}

class _FreeTalkInputDockState extends State<_FreeTalkInputDock> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_handleChanged);
  }

  @override
  void didUpdateWidget(covariant _FreeTalkInputDock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_handleChanged);
      widget.controller.addListener(_handleChanged);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_handleChanged);
    super.dispose();
  }

  void _handleChanged() {
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.colorsOf(context);
    final canSend = widget.controller.text.trim().isNotEmpty && !widget.busy;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
      decoration: BoxDecoration(
        color: palette.background,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 14,
            offset: const Offset(0, -5),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          IconButton.filledTonal(
            onPressed: widget.bootstrapping ? null : widget.onMicPressed,
            icon: widget.bootstrapping
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(
                    widget.listening
                        ? Icons.stop_rounded
                        : Icons.mic_none_rounded,
                  ),
            tooltip: widget.listening ? '停止聆听' : '语音输入',
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: widget.controller,
              focusNode: widget.focusNode,
              minLines: 1,
              maxLines: 3,
              enabled: !widget.busy,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => widget.onSend(),
              decoration: InputDecoration(
                hintText: widget.listening ? '正在听你说...' : '也可以直接打字',
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filled(
            onPressed: canSend ? widget.onSend : null,
            icon: const Icon(Icons.arrow_upward_rounded),
            tooltip: '发送',
          ),
        ],
      ),
    );
  }
}
