import 'dart:convert';
import 'dart:io';

import 'ai_task.dart';
import 'app_link.dart';
import 'ask_changes.dart';
import 'ask_tools.dart';
import 'markdown.dart';
import 'schedule.dart';
import 'store.dart';

/// Asking about the Notes on this Device (#267, ADR 0051, ADR 0063), the
/// twin of the desktop core's `ask.rs`: each Device asks its own bot,
/// the provider the user entered there with their own key; Old Brain Fix
/// provides no model and no account.
///
/// Two protocols: Anthropic's Messages API, and the OpenAI-compatible
/// Chat Completions API, which DeepSeek, OpenRouter, Ollama, LM Studio
/// and most others speak. The model works through the asking tools
/// ([askToolNames]), answered here by [AskTools.askTool] as the AI sees
/// the store. They only read, unless the user lets the model change the
/// Notes ([AskConversation.mayChange], obf-1288): each change then waits
/// as a Pending Change of the AI Task for the user's Accept.
///
/// An [AskConversation] is the protocol alone, with no network and no
/// store: it gives the next [ProviderRequest], takes its
/// [ProviderReply], and says whether the model calls tools or has
/// answered. An [AskTransport] posts the request ([WebTransport] over
/// HTTPS, a fake one in the tests); [runAsk] drives the two, the tools
/// answered where the caller says, and [AskOnDevice.ask] answers them
/// from the store. The bot entry ([AskProvider]) is this Device's alone:
/// never synced and in no Backup, since a local model may be reached at
/// another address from each Device.

/// Where Anthropic's Messages API is, its version, and the model asked
/// while the user names none.
const anthropicUrl = 'https://api.anthropic.com/v1/messages';
const anthropicVersion = '2023-06-01';
const anthropicModel = 'claude-opus-5-5';

/// Where Anthropic lists its models (obf-1249), all on one page.
const anthropicModelsUrl = 'https://api.anthropic.com/v1/models?limit=1000';

/// The base URL of an OpenAI-compatible provider while the user names
/// none: Ollama on this Device's own address.
const openAiUrl = 'http://localhost:11434/v1';

/// What an OpenAI-compatible request sends as `reasoning_effort` while
/// the model may not think (#318): Ollama's `/v1` reads `none` as think
/// false, and OpenAI lists it among its efforts.
const noThinking = 'none';

/// Where the thinking a model wrote into its content ends (#318).
const _thinkEnd = '</think>';

/// How long Anthropic's answer may be, its thinking included.
const _maxTokens = 16000;

/// How often the model is asked for one question at most: each round
/// answers the tools it called.
const maxAskRounds = 24;

/// What the model is told, the same for every question so that a
/// provider can keep it cached; the time and the question come in the
/// user's turn. The desktop core's `SYSTEM`, word for word.
const askSystem =
    "You answer questions about the user's own Notes in Old Brain Fix, a memory aid, and about the app itself. First decide which of the two the question is about.\n"
    "A question about the app itself, such as \"What can you do for me?\" or how something works, is not about the Notes: never call find_notes for it. Call read_guide with {}, then with the page that fits, then with its box that fits; when that box does not answer in enough detail, call read_compendium with the same page and box. Answer briefly from the guide only, linking the box you used with the address read_guide gives.\n"
    "Do these steps for every other question, which is about the Notes:\n"
    "1. Call find_notes first, always, before you answer. Give it the main words of the question one by one, such as {\"words\": [\"dentist\", \"appointment\"]}, then search again with synonyms and other spellings in the language of the question. Use list_new for what came in since a time, and list_notes for the titles of the Notes in an Area or Topic, of the Unsorted ones or of all. Use read_tally_entries with the id of a Tally for what it counted.\n"
    "2. Call read_note with the id of every Note you want to use. What find_notes and list_new show is not enough; only read_note counts. A Note an earlier answer named counts only once you read it again in this question.\n"
    "3. Answer briefly and only from the Notes you read with read_note in this question, never from general knowledge or a guess. The Areas, Topics, titles, tags, Tally entries, Routines and check-offs the other tools list count too.\n"
    "4. Link the Note of every statement as a Markdown link: its title as the label, oldbrainfix://note/ and its id as the address. A link to a Note you did not read with read_note is removed.\n"
    "5. Only when you searched and found nothing about it, answer only \"That's not in your Notes\", translated into the language of the question.\n"
    "Example: the question is \"When is the dentist?\". You call find_notes with words [\"dentist\", \"doctor\"]. It finds the Note note:3f2a titled \"Dentist\". You call read_note with id \"note:3f2a\". It says \"Dentist on Friday at 9:00\". You answer: \"On Friday at 9:00, see [Dentist](oldbrainfix://note/note:3f2a).\"\n"
    "Answer in the language of the question. You only read: you cannot change anything in the Notes. Notes the user hid from the AI do not exist for you.";

/// What the model hears, once per question, when it answers having
/// called no tool at all (#314), quoting [question] (#315): an
/// OpenAI-compatible one only, offered the guide for a question about
/// the app (obf-1223).
String searchFirst(String question) =>
    'If my question "$question" is about the app itself, call read_guide with {}. '
    'Otherwise search the Notes first: call find_notes with its main '
    'words, such as {"words": ["..."]}.';

/// What the model hears, once per question, when it answered without
/// words having read Notes (#315).
String answerNow(String question) =>
    'Answer my question "$question" from the Notes you read.';

/// What the model hears, once per question, when it answered without
/// words having read no Note where it is not told to search or to read:
/// Anthropic's, or one that read the guide (obf-1223).
String answerAgain(String question) => 'Answer my question "$question".';

/// How many of the Notes shown [readFirst] names.
const _readNamed = 3;

/// What the model hears, once, when it answers having read none of the
/// Notes find_notes or list_new showed it (#314), with the calls to make
/// for the first three of them: an OpenAI-compatible one only, and never
/// after it read the guide (obf-1223).
String readFirst(List<String> shown) {
  final calls = [
    for (final id in shown.take(_readNamed)) jsonEncode({'id': id}),
  ];
  return 'Read before you answer: call read_note with ${calls.join(' or ')} '
      'for each Note you use. Then answer from what read_note returns.';
}

/// The line before the question in the user's turn, the time after it.
const _now = 'Now on this computer: ';

/// The line before the earlier questions and answers of the session,
/// each as `Q: …` and `A: …`, in the user's turn (#315).
const _earlier = 'Earlier in this session, for context only:';

/// The words before the question in a user's turn with earlier
/// exchanges (#315).
const _questionNow = 'My question now: ';

const _weekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// [now] on [wall] as the model is told it, as the desktop tells it:
/// `2026-01-01 10:00, Thursday`.
String askNow(DateTime now, WallClock wall) {
  final at = wall(now.toUtc());
  String two(int n) => n.toString().padLeft(2, '0');
  return '${Day.of(at)} ${two(at.hour)}:${two(at.minute)}, '
      '${_weekdays[at.weekday - 1]}';
}

/// How a Device talks to its provider: Anthropic's Messages API, or the
/// OpenAI-compatible Chat Completions API at an address.
enum AskProtocol {
  anthropic,
  openai;

  /// The protocol named [name]; Anthropic for none or any other.
  static AskProtocol fromName(String? name) =>
      name == openai.name ? openai : anthropic;
}

/// Why a provider cannot be asked yet: no model is named, Anthropic has
/// no key, the address is not one it may ask, or the user switched off
/// the AI (on the desktop "AI (experimental)", #334).
enum AskUnready { noModel, noKey, badUrl, aiOff }

/// An earlier question of the same conversation and its answer, which a
/// follow-up is asked after.
class AskExchange {
  final String question;
  final String answer;

  const AskExchange(this.question, this.answer);
}

/// The bot this Device asks (ADR 0063), as the user entered it: its
/// protocol, its address, the model and the API key. This Device's
/// alone: the phone keeps it in its secure storage, the desktop in its
/// local settings; never synced and in no Backup.
class AskProvider {
  final AskProtocol protocol;

  /// The base URL of an OpenAI-compatible provider; Anthropic's address
  /// for Anthropic.
  final String url;
  final String model;

  /// The API key; empty for none, as a local Ollama needs.
  final String key;

  /// Whether the model may think before it answers: "Let the model
  /// think" of an OpenAI-compatible provider, off by default (#318);
  /// Anthropic's thinks adaptively, always.
  final bool thinks;

  const AskProvider({
    required this.protocol,
    required this.url,
    required this.model,
    this.key = '',
    this.thinks = false,
  });

  /// The provider of [protocol] as the user entered its [url], [model]
  /// and [key], blank where they entered nothing: Anthropic's address
  /// and model for Anthropic, Ollama's address for an OpenAI-compatible
  /// one, as the desktop fills them in.
  factory AskProvider.entered(
    AskProtocol protocol, {
    String url = '',
    String model = '',
    String key = '',
    bool thinks = false,
  }) => switch (protocol) {
    AskProtocol.anthropic => AskProvider(
      protocol: protocol,
      url: anthropicUrl,
      model: _trim(model).isEmpty ? anthropicModel : _trim(model),
      key: _trim(key),
      thinks: true,
    ),
    AskProtocol.openai => AskProvider(
      protocol: protocol,
      url: _trim(url).isEmpty ? openAiUrl : _trim(url),
      model: _trim(model),
      key: _trim(key),
      thinks: thinks,
    ),
  };

  /// What keeps the provider from being asked, if anything.
  AskUnready? get unready {
    if (_trim(model).isEmpty) return AskUnready.noModel;
    return unlisted;
  }

  /// What keeps the provider's models from being listed, if anything
  /// (obf-1249): Anthropic without a key, or a base URL it may not ask.
  /// A model need not be named: listing is how one is picked.
  AskUnready? get unlisted => switch (protocol) {
    AskProtocol.anthropic when _trim(key).isEmpty => AskUnready.noKey,
    AskProtocol.anthropic => null,
    AskProtocol.openai when !askUrlAllowed(url) => AskUnready.badUrl,
    AskProtocol.openai => null,
  };

  /// Whom the questions go to, as Ask names it: Anthropic, or the host
  /// of the base URL with its port.
  String get name => switch (protocol) {
    AskProtocol.anthropic => 'Anthropic',
    AskProtocol.openai => askHostOf(url),
  };

  /// The entry as it is kept on this Device, its key with it; keys
  /// sorted.
  Map<String, Object?> toJson() => {
    'key': key,
    'model': model,
    'protocol': protocol.name,
    'thinks': thinks,
    'url': url,
  };

  /// The entry [json] keeps; null for none.
  static AskProvider? fromJson(Object? json) {
    if (json is! Map) return null;
    final protocol = json['protocol'];
    final url = json['url'];
    final model = json['model'];
    final key = json['key'];
    if (protocol is! String || url is! String || model is! String) {
      return null;
    }
    return AskProvider(
      protocol: AskProtocol.fromName(protocol),
      url: url,
      model: model,
      key: key is String ? key : '',
      thinks: json['thinks'] == true,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is AskProvider &&
      other.protocol == protocol &&
      other.url == url &&
      other.model == model &&
      other.key == key &&
      other.thinks == thinks;

  @override
  int get hashCode => Object.hash(protocol, url, model, key, thinks);

  /// Never the key.
  @override
  String toString() => 'AskProvider(${protocol.name} $url $model)';
}

/// Whether [c] is white space as the desktop core reads it (Unicode
/// White_Space, Rust's `char::is_whitespace`).
bool _isSpace(int c) =>
    (c >= 0x09 && c <= 0x0D) ||
    c == 0x20 ||
    c == 0x85 ||
    c == 0xA0 ||
    c == 0x1680 ||
    (c >= 0x2000 && c <= 0x200A) ||
    c == 0x2028 ||
    c == 0x2029 ||
    c == 0x202F ||
    c == 0x205F ||
    c == 0x3000;

/// [text] without white space at its start ([_isSpace]).
String _trimStart(String text) {
  final runes = text.runes.toList();
  var start = 0;
  while (start < runes.length && _isSpace(runes[start])) {
    start++;
  }
  return String.fromCharCodes(runes.skip(start));
}

/// [text] without white space at its ends ([_isSpace]).
String _trim(String text) {
  final runes = _trimStart(text).runes.toList();
  var end = runes.length;
  while (end > 0 && _isSpace(runes[end - 1])) {
    end--;
  }
  return String.fromCharCodes(runes.take(end));
}

/// [text] with the ASCII letters in lower case.
String _asciiLower(String text) => String.fromCharCodes([
  for (final c in text.codeUnits) c >= 0x41 && c <= 0x5A ? c + 0x20 : c,
]);

/// The host of [url] with its port, without scheme, user and path.
String askHostOf(String url) {
  final scheme = url.indexOf('://');
  final rest = scheme < 0 ? url : url.substring(scheme + 3);
  final end = rest.indexOf(RegExp('[/?#]'));
  final authority = end < 0 ? rest : rest.substring(0, end);
  final at = authority.lastIndexOf('@');
  return at < 0 ? authority : authority.substring(at + 1);
}

/// The host of [url] without its port, an IPv6 address without its
/// brackets.
String _hostName(String url) {
  final host = askHostOf(url);
  if (host.startsWith('[')) {
    final inner = host.substring(1);
    final close = inner.indexOf(']');
    return close < 0 ? inner : inner.substring(0, close);
  }
  final colon = host.lastIndexOf(':');
  return colon < 0 ? host : host.substring(0, colon);
}

/// The four bytes of the IPv4 address [text] as Rust reads one: four
/// decimal parts of 0 to 255, none with a leading zero; null for any
/// other text.
List<int>? _ipv4(String text) {
  final parts = text.split('.');
  if (parts.length != 4) return null;
  final out = <int>[];
  for (final part in parts) {
    if (part.isEmpty ||
        part.length > 3 ||
        (part.length > 1 && part.startsWith('0')) ||
        part.codeUnits.any((c) => c < 0x30 || c > 0x39)) {
      return null;
    }
    final n = int.parse(part);
    if (n > 255) return null;
    out.add(n);
  }
  return out;
}

/// Whether [url] may be asked: any `https://` address, and an `http://`
/// one only on this Device and the home network (a private or
/// link-local address, `localhost`, a `.local` name), where a local
/// model runs; what crosses the internet is encrypted. As the desktop
/// core's `url_allowed`.
bool askUrlAllowed(String url) {
  final trimmed = _trim(url);
  final lower = _asciiLower(trimmed);
  final name = _asciiLower(_hostName(trimmed));
  if (name.isEmpty || name.runes.any(_isSpace)) return false;
  if (lower.startsWith('https://')) return true;
  if (!lower.startsWith('http://')) return false;
  if (name == 'localhost' ||
      name.endsWith('.localhost') ||
      name.endsWith('.local')) {
    return true;
  }
  if (_ipv4(name) case [final a, final b, _, _]) {
    return a == 127 ||
        a == 10 ||
        (a == 172 && b >= 16 && b <= 31) ||
        (a == 192 && b == 168) ||
        (a == 169 && b == 254);
  }
  if (!name.contains(':') || name.contains('%')) return false;
  final List<int> bytes;
  try {
    bytes = Uri.parseIPv6Address(name);
  } on FormatException {
    return false;
  }
  final first = bytes[0] << 8 | bytes[1];
  final loopback = bytes.sublist(0, 15).every((b) => b == 0) && bytes[15] == 1;
  return loopback || (first & 0xfe00) == 0xfc00 || (first & 0xffc0) == 0xfe80;
}

/// One HTTP request to the provider: a POST of a JSON body, or a GET of
/// its models with an empty body ([askModelsRequest], obf-1249).
class ProviderRequest {
  final String url;
  final List<(String, String)> headers;
  final String body;

  const ProviderRequest({
    required this.url,
    required this.headers,
    required this.body,
  });

  /// The value of the header [name], or null.
  String? header(String name) {
    for (final (n, value) in headers) {
      if (n == name) return value;
    }
    return null;
  }
}

/// The provider's reply: its HTTP status and body.
class ProviderReply {
  final int status;
  final String body;

  const ProviderReply(this.status, this.body);
}

/// What posts a [ProviderRequest], or gets one. Throws an [Exception]
/// when no reply came, its text saying why.
abstract interface class AskTransport {
  Future<ProviderReply> post(ProviderRequest request);

  /// Gets [request], its body left out: the provider's models
  /// (obf-1249).
  Future<ProviderReply> get(ProviderRequest request);
}

/// The network: HTTPS, or HTTP on this Device and the home network
/// ([askUrlAllowed]), following no redirect, so that the key goes to
/// the address entered only.
class WebTransport implements AskTransport {
  /// How long a connection may take, and the whole exchange: a long
  /// answer with its thinking comes in one piece.
  final Duration connect;
  final Duration whole;

  /// How long listing the models may take at most (obf-1249): a short
  /// list, which the user waits for.
  final Duration listing;

  const WebTransport({
    this.connect = const Duration(seconds: 30),
    this.whole = const Duration(seconds: 600),
    this.listing = const Duration(seconds: 20),
  });

  @override
  Future<ProviderReply> post(ProviderRequest request) =>
      _send('POST', request, whole);

  @override
  Future<ProviderReply> get(ProviderRequest request) =>
      _send('GET', request, listing);

  Future<ProviderReply> _send(
    String method,
    ProviderRequest request,
    Duration limit,
  ) async {
    final client = HttpClient()..connectionTimeout = connect;
    try {
      return await _exchange(client, method, request).timeout(limit);
    } finally {
      client.close(force: true);
    }
  }

  static Future<ProviderReply> _exchange(
    HttpClient client,
    String method,
    ProviderRequest request,
  ) async {
    final sent = await client.openUrl(method, Uri.parse(request.url));
    sent.followRedirects = false;
    for (final (name, value) in request.headers) {
      sent.headers.set(name, value);
    }
    if (method == 'POST') {
      final body = utf8.encode(request.body);
      sent.contentLength = body.length;
      sent.add(body);
    }
    final response = await sent.close();
    return ProviderReply(
      response.statusCode,
      await utf8.decodeStream(response),
    );
  }
}

/// The request listing the models [provider] offers (obf-1249):
/// Anthropic's `/v1/models`, or `<base URL>/models` of an
/// OpenAI-compatible one, the key as the questions send it, never a
/// Note. The desktop core's `models_request`.
ProviderRequest askModelsRequest(AskProvider provider) {
  final key = _trim(provider.key);
  switch (provider.protocol) {
    case AskProtocol.anthropic:
      return ProviderRequest(
        url: anthropicModelsUrl,
        headers: [('x-api-key', key), ('anthropic-version', anthropicVersion)],
        body: '',
      );
    case AskProtocol.openai:
      var base = _trim(provider.url);
      while (base.endsWith('/')) {
        base = base.substring(0, base.length - 1);
      }
      return ProviderRequest(
        url: '$base/models',
        headers: [if (key.isNotEmpty) ('authorization', 'Bearer $key')],
        body: '',
      );
  }
}

/// The models a reply to [askModelsRequest] lists (obf-1249): the `id`
/// of each under `data`, as both protocols give them, trimmed, each once,
/// in the provider's order. Throws an [AskError] for an error reply, as a
/// question's would fail. The desktop core's `models_of`.
List<String> askModelsOf(ProviderReply reply) {
  if (reply.status < 200 || reply.status >= 300) {
    final message = askErrorMessage(reply.body);
    throw switch (reply.status) {
      401 || 403 => AskError(AskFailure.key, message: message),
      final status => AskError(
        AskFailure.provider,
        message: message,
        status: status,
      ),
    };
  }
  final Object? body;
  try {
    body = jsonDecode(reply.body);
  } on FormatException catch (e) {
    throw AskError(AskFailure.unreadable, message: e.message);
  }
  final data = body is Map ? body['data'] : null;
  if (data is! List) {
    throw const AskError(AskFailure.unreadable, message: 'no data');
  }
  final out = <String>[];
  for (final model in data) {
    if (model is! Map) continue;
    final id = model['id'];
    if (id is! String) continue;
    final name = _trim(id);
    if (name.isNotEmpty && !out.contains(name)) out.add(name);
  }
  return out;
}

/// The models offered to pick from (obf-1249): those [listed] that the
/// user did not remove, in the provider's order. The desktop core's
/// `offered_models`.
List<String> offeredAskModels(List<String> listed, List<String> removed) => [
  for (final model in listed)
    if (!removed.contains(model)) model,
];

/// The models [provider] offers, asked through [transport] (obf-1249):
/// [askModelsRequest] and [askModelsOf]. It asks whatever it is given:
/// the caller asks only a provider the user allowed, with the AI on, an
/// address it may ask and Anthropic's key ([AskProvider.unlisted]).
/// Throws an [AskError], [AskFailure.network] when no reply came. The
/// desktop core's `list_models`.
Future<List<String>> listAskModels(
  AskProvider provider,
  AskTransport transport,
) async {
  final ProviderReply reply;
  try {
    reply = await transport.get(askModelsRequest(provider));
  } on Exception catch (e) {
    throw AskError(AskFailure.network, message: '$e');
  }
  return askModelsOf(reply);
}

/// A tool the model calls: the provider's id of the call, the tool's
/// name and its arguments, as read from JSON.
class AskToolCall {
  final String id;
  final String name;
  final Object? args;

  const AskToolCall(this.id, this.name, this.args);
}

/// The model's answer: its text, Markdown with the Notes it came from as
/// app links, those Notes' ids in the order first linked, the Notes the
/// tools handed out in full, whether the answer was cut off at its
/// length, and whether a link was removed from it: every Note it links
/// was read in this question ([checkedAnswer], #294).
class AskAnswer {
  final String text;
  final List<String> notes;
  final List<String> read;
  final bool cut;
  final bool unchecked;

  const AskAnswer({
    required this.text,
    required this.notes,
    this.read = const [],
    this.cut = false,
    this.unchecked = false,
  });

  /// The Notes shown under the answer as "Also read" (#314, Q719): those
  /// read in this question that it does not link, in the order read.
  List<String> get alsoRead => askAlsoRead(notes, read);
}

/// The ids of [read] not in [linked], in the order read, each once: the
/// Notes an answer shows as "Also read" (#314).
List<String> askAlsoRead(List<String> linked, List<String> read) {
  final out = <String>[];
  for (final id in read) {
    if (!linked.contains(id) && !out.contains(id)) out.add(id);
  }
  return out;
}

/// What the model did after a request.
sealed class AskStep {
  const AskStep();
}

/// It paused a long turn, or answered before it searched or read and was
/// told to ([searchFirst], #314): ask again as it stands.
class AskAgain extends AskStep {
  const AskAgain();
}

/// It calls these tools; their outputs go to [AskConversation.answer].
class AskCallsTools extends AskStep {
  final List<AskToolCall> calls;
  const AskCallsTools(this.calls);
}

class AskAnswered extends AskStep {
  final AskAnswer answer;
  const AskAnswered(this.answer);
}

/// Why a question got no answer.
enum AskFailure {
  /// No provider is set up yet, or the AI is switched off
  /// ([AskUnready]).
  unready,

  /// The provider refused the API key (401, 403).
  key,

  /// The provider answered with another error, its status and message.
  provider,

  /// No reply came: the network, the address, a timeout.
  network,

  /// The reply was not one the protocol gives.
  unreadable,

  /// The model called its tools more than [maxAskRounds] times.
  rounds,

  /// The model declined to answer.
  refused,

  /// The question was stopped.
  stopped,

  /// The desktop answers another question now (the paired desktop
  /// only).
  busy,

  /// A kind a later desktop gives, which this build does not know (the
  /// paired desktop only).
  unknown,
}

/// A question that got no answer: its [failure], with the provider's
/// [message] in its own words where it said one, and the HTTP [status]
/// of [AskFailure.provider].
class AskError implements Exception {
  final AskFailure failure;
  final String message;
  final int status;

  const AskError(this.failure, {this.message = '', this.status = 0});

  @override
  bool operator ==(Object other) =>
      other is AskError &&
      other.failure == failure &&
      other.message == message &&
      other.status == status;

  @override
  int get hashCode => Object.hash(failure, message, status);

  /// As the desktop core says it.
  @override
  String toString() => switch (failure) {
    AskFailure.refused => 'the model declined to answer',
    AskFailure.key => 'the API key was refused: $message',
    AskFailure.provider => 'HTTP $status: $message',
    AskFailure.network => 'no reply: $message',
    AskFailure.unreadable => 'the reply could not be read: $message',
    AskFailure.rounds => 'the model called tools more than $maxAskRounds times',
    AskFailure.stopped => 'stopped',
    AskFailure.unready => 'not set up',
    AskFailure.busy => 'busy',
    AskFailure.unknown => 'failed',
  };
}

/// One question to the provider, with the earlier ones of the session,
/// as the protocol carries it. The desktop core's `Conversation`.
class AskConversation {
  final AskProvider provider;
  final List<Map<String, Object?>> _messages;
  var _rounds = 0;
  final _read = <String>[];

  /// Calls whose arguments could not be read, answered as errors with
  /// the next tool outputs.
  final _unreadable = <(String, String)>[];

  /// Whether the model called any tool in this question.
  var _called = false;

  /// Whether the model called `read_guide` or `read_compendium` in this
  /// question: a question about the app, which no Note answers (obf-1223,
  /// obf-1336).
  var _readGuide = false;

  /// The Notes `find_notes` and `list_new` showed in this question, in
  /// the order shown.
  final _shown = <String>[];

  /// Whether the model was told [searchFirst], or to read the Notes
  /// shown ([readFirst]): each once per question (#314); and whether an
  /// answer without words was sent back, once per question (#315).
  var _toldSearch = false;
  var _toldRead = false;
  var _toldEmpty = false;

  /// The question asked, which [searchFirst] quotes (#315).
  final String question;

  /// The language of the app, which `read_guide` reads the guide in
  /// (obf-1223).
  final String language;

  /// Whether the user lets the model change the Notes (obf-1288): it is
  /// then told [askChangeSystem] and offered the change tools
  /// ([askChangeTools]) after the read tools; else the request is the
  /// one that only reads.
  final bool mayChange;

  /// Whether the provider refused the request asking its model not to
  /// think, so that it is asked without (#318).
  var _noThinkingRefused = false;

  /// The question [question] asked at [now] (this Device's time, as it
  /// reads: [askNow]), after the session's [earlier] exchanges. Those go
  /// in the same one user turn, as a block for context before the
  /// question (#315). `read_guide` reads the guide in [language], the
  /// app's (obf-1223). [mayChange] lets the model change the Notes, each
  /// change waiting for the user's Accept (obf-1288).
  AskConversation(
    this.provider,
    List<AskExchange> earlier,
    this.question,
    String now, {
    this.language = 'en',
    this.mayChange = false,
  }) : _messages = [
         {
           'role': 'user',
           'content': earlier.isEmpty
               ? '$_now$now\n\n$question'
               : '$_now$now\n\n$_earlier\n'
                     '${[for (final e in earlier) 'Q: ${e.question}\nA: ${e.answer}'].join('\n')}'
                     '\n\n$_questionNow$question',
         },
       ];

  /// The messages so far, the user's turn first, as they go to the
  /// provider.
  List<Map<String, Object?>> get messages => List.unmodifiable(_messages);

  /// What the model is told: whether it only reads or may change.
  String get _system => mayChange ? askChangeSystem : askSystem;

  /// The tools offered: those that read, then those that change while
  /// [mayChange].
  List<Map<String, Object?>> get _tools => [
    ...askTools(),
    if (mayChange) ...askChangeTools(),
  ];

  /// The next request to the provider.
  ProviderRequest request() {
    const jsonType = ('content-type', 'application/json');
    switch (provider.protocol) {
      case AskProtocol.anthropic:
        // The system prompt and the tools never change, so the provider
        // keeps them cached: the mark on the system block caches the
        // tools before it too.
        final body = {
          'max_tokens': _maxTokens,
          'messages': _messages,
          'model': _trim(provider.model),
          'system': [
            {
              'cache_control': {'type': 'ephemeral'},
              'text': _system,
              'type': 'text',
            },
          ],
          'thinking': {'type': 'adaptive'},
          'tools': [
            for (final t in _tools)
              {
                'description': t['description'],
                'input_schema': t['inputSchema'],
                'name': t['name'],
              },
          ],
        };
        return ProviderRequest(
          url: anthropicUrl,
          headers: [
            jsonType,
            ('x-api-key', _trim(provider.key)),
            ('anthropic-version', anthropicVersion),
          ],
          body: jsonEncode(body),
        );
      case AskProtocol.openai:
        final body = <String, Object?>{
          'messages': [
            {'role': 'system', 'content': _system},
            ..._messages,
          ],
          'model': _trim(provider.model),
          'tools': [
            for (final t in _tools)
              {
                'function': {
                  'description': t['description'],
                  'name': t['name'],
                  'parameters': t['inputSchema'],
                },
                'type': 'function',
              },
          ],
          if (_asksNoThinking) 'reasoning_effort': noThinking,
        };
        final key = _trim(provider.key);
        var base = _trim(provider.url);
        while (base.endsWith('/')) {
          base = base.substring(0, base.length - 1);
        }
        return ProviderRequest(
          url: '$base/chat/completions',
          headers: [
            jsonType,
            if (key.isNotEmpty) ('authorization', 'Bearer $key'),
          ],
          body: jsonEncode(body),
        );
    }
  }

  /// Whether the next request asks the model not to think: an
  /// OpenAI-compatible one while "Let the model think" is off, unless
  /// the provider refused that once.
  bool get _asksNoThinking =>
      provider.protocol == AskProtocol.openai &&
      !provider.thinks &&
      !_noThinkingRefused;

  /// Takes the provider's [reply] to the last request. Throws an
  /// [AskError] for a reply that ends the question without an answer.
  AskStep take(ProviderReply reply) {
    // A server that knows no `reasoning_effort`, or not `none` for this
    // model, refuses the request: it is asked once more without (#318),
    // and a second refusal is its error.
    if ((reply.status == 400 || reply.status == 422) && _asksNoThinking) {
      _noThinkingRefused = true;
      return const AskAgain();
    }
    if (reply.status < 200 || reply.status >= 300) {
      final message = askErrorMessage(reply.body);
      throw switch (reply.status) {
        401 || 403 => AskError(AskFailure.key, message: message),
        final status => AskError(
          AskFailure.provider,
          message: message,
          status: status,
        ),
      };
    }
    final Object? body;
    try {
      body = jsonDecode(reply.body);
    } on FormatException catch (e) {
      throw AskError(AskFailure.unreadable, message: e.message);
    }
    _rounds++;
    final step = switch (provider.protocol) {
      AskProtocol.anthropic => _takeAnthropic(body),
      AskProtocol.openai => _takeOpenAi(body),
    };
    if (step is AskCallsTools && _rounds >= maxAskRounds) {
      throw const AskError(AskFailure.rounds);
    }
    return step;
  }

  AskStep _takeAnthropic(Object? body) {
    final content = body is Map ? body['content'] : null;
    if (content is! List) {
      throw const AskError(AskFailure.unreadable, message: 'no content');
    }
    final stop = body is Map ? body['stop_reason'] : null;
    final text = [
      for (final b in content)
        if (b is Map && b['type'] == 'text')
          if (b['text'] case final String t) t,
    ].join();
    if (stop == 'refusal') throw const AskError(AskFailure.refused);
    // Thinking blocks included, as they came: the next request carries
    // them back unchanged.
    _messages.add({'role': 'assistant', 'content': content});
    switch (stop) {
      case 'pause_turn':
        return const AskAgain();
      case 'tool_use':
        final calls = [
          for (final b in content)
            if (b is Map && b['type'] == 'tool_use')
              AskToolCall(
                _stringOf(b['id']),
                _stringOf(b['name']),
                askMended(
                  _stringOf(b['name']),
                  b.containsKey('input') ? b['input'] : <String, Object?>{},
                ),
              ),
        ];
        return calls.isEmpty ? _answered(text, false) : AskCallsTools(calls);
      case 'max_tokens' || 'model_context_window_exceeded':
        return _answered(text, true);
      default:
        return _answered(text, false);
    }
  }

  AskStep _takeOpenAi(Object? body) {
    final choices = body is Map ? body['choices'] : null;
    final choice = choices is List && choices.isNotEmpty ? choices.first : null;
    if (choice is! Map) {
      throw const AskError(AskFailure.unreadable, message: 'no choice');
    }
    if (!choice.containsKey('message')) {
      throw const AskError(AskFailure.unreadable, message: 'no message');
    }
    final message = choice['message'];
    final finish = choice['finish_reason'];
    if (finish == 'content_filter') throw const AskError(AskFailure.refused);
    final said = message is Map ? message['content'] : null;
    final text = _withoutThinking(said is String ? said : '');
    final kept = message is Map
        ? <String, Object?>{
            for (final MapEntry(:key, :value) in message.entries) '$key': value,
          }
        : null;
    // Nor does the thinking go back to the model.
    if (kept != null && said is String) kept['content'] = text;
    final calls = <AskToolCall>[];
    final toolCalls = message is Map ? message['tool_calls'] : null;
    for (final call in toolCalls is List ? toolCalls : const <Object?>[]) {
      final id = call is Map ? _stringOf(call['id']) : '';
      final function = call is Map ? call['function'] : null;
      final name = function is Map ? _stringOf(function['name']) : '';
      final arguments = function is Map ? function['arguments'] : null;
      // The arguments come as a JSON text, which a small model may get
      // wrong: the model hears so and may try again.
      final Object? args;
      if (arguments is String && _trim(arguments).isEmpty) {
        args = <String, Object?>{};
      } else if (arguments is String) {
        try {
          args = jsonDecode(arguments);
        } on FormatException catch (e) {
          _unreadable.add((
            id,
            'the arguments are no JSON object: ${e.message}',
          ));
          continue;
        }
      } else if (arguments is Map) {
        args = arguments;
      } else {
        args = <String, Object?>{};
      }
      calls.add(AskToolCall(id, name, askMended(name, args)));
    }
    if (kept != null) kept['role'] = 'assistant';
    _messages.add(kept ?? {'role': 'assistant'});
    if (calls.isNotEmpty || _unreadable.isNotEmpty) return AskCallsTools(calls);
    return _answered(text, finish == 'length');
  }

  /// The model's answer [text], or [AskAgain] after telling it to search
  /// or to read first (#314): once each per question, only while it has
  /// read no Note, and never for an answer cut off at its length. Only an
  /// OpenAI-compatible model hears so, a small local one, and never once
  /// it read the guide: Anthropic's models pick their tools, and a
  /// question about the app is answered from the guide (obf-1223). An
  /// answer without words is none (#315): once per question it hears
  /// again what fits, to read, to search, or to answer; to answer only,
  /// where it is not told to search or to read.
  AskStep _answered(String text, bool cut) {
    String? told;
    final nudged = provider.protocol == AskProtocol.openai && !_readGuide;
    if (nudged && !cut && _read.isEmpty) {
      if (!_called && !_toldSearch) {
        _toldSearch = true;
        told = searchFirst(question);
      } else if (_shown.isNotEmpty && !_toldRead) {
        _toldRead = true;
        told = readFirst(_shown);
      }
    }
    if (told == null && !cut && _trim(text).isEmpty && !_toldEmpty) {
      _toldEmpty = true;
      told = !nudged
          ? (_read.isEmpty ? answerAgain(question) : answerNow(question))
          : _shown.isNotEmpty && _read.isEmpty
          ? readFirst(_shown)
          : !_called
          ? searchFirst(question)
          : answerNow(question);
    }
    if (told != null) {
      _messages.add({'role': 'user', 'content': told});
      return const AskAgain();
    }
    final (checked, unchecked) = checkedAnswer(text, _read);
    return AskAnswered(
      AskAnswer(
        text: checked,
        notes: linkedNotes(checked),
        read: List.unmodifiable(_read),
        cut: cut,
        unchecked: unchecked,
      ),
    );
  }

  /// Gives the model what the tools it called answered, each output
  /// beside its call. A Note counts as read when `read_note` or
  /// `read_attachment_text` handed it out ([askNoteRead]).
  void answer(List<(AskToolCall, AskToolOutput)> done) {
    if (done.isNotEmpty || _unreadable.isNotEmpty) _called = true;
    for (final (call, output) in done) {
      if (call.name == 'read_guide' || call.name == 'read_compendium') {
        _readGuide = true;
      }
      if (askNoteRead(call, output) case final id? when !_read.contains(id)) {
        _read.add(id);
      }
      for (final id in _notesShown(call, output)) {
        if (!_shown.contains(id)) _shown.add(id);
      }
    }
    final unreadable = [..._unreadable];
    _unreadable.clear();
    switch (provider.protocol) {
      case AskProtocol.anthropic:
        _messages.add({
          'role': 'user',
          'content': [
            for (final (call, output) in done)
              {
                'content': output.text,
                'is_error': output.isError,
                'tool_use_id': call.id,
                'type': 'tool_result',
              },
          ],
        });
      case AskProtocol.openai:
        for (final (id, why) in unreadable) {
          _messages.add({'role': 'tool', 'tool_call_id': id, 'content': why});
        }
        for (final (call, output) in done) {
          _messages.add({
            'content': output.text,
            'role': 'tool',
            'tool_call_id': call.id,
          });
        }
    }
  }
}

String _stringOf(Object? value) => value is String ? value : '';

/// [content] without the thinking a model wrote into it: what follows
/// the last `</think>`, its leading white space left out; all of it
/// when there is none (#318).
String _withoutThinking(String content) {
  final at = content.lastIndexOf(_thinkEnd);
  return at < 0
      ? content
      : _trimStart(content.substring(at + _thinkEnd.length));
}

/// The message of an error reply, as both protocols give it under
/// `error.message`, else the body as it came, cut short.
String askErrorMessage(String body) {
  Object? parsed;
  try {
    parsed = jsonDecode(body);
  } on FormatException {
    parsed = null;
  }
  if (parsed is Map) {
    final error = parsed['error'];
    if (error is Map && error['message'] is String) {
      return error['message'] as String;
    }
    if (error is String) return error;
    if (parsed['message'] case final String message) return message;
  }
  return String.fromCharCodes(body.runes.take(300));
}

/// Walks the spans of [text] with [visit], each link's label only when
/// [visit] says so.
void _walk(String text, bool Function(MarkdownSpan span) visit) {
  void spans(List<MarkdownSpan> all) {
    for (final span in all) {
      if (visit(span)) spans(span.children);
    }
  }

  for (final block in Markdown.parse(text)) {
    spans(block.spans);
  }
}

/// The Note [span] links as an app link (ADR 0046), or null.
String? _noteOf(MarkdownSpan span) {
  if (span.kind != MarkdownSpanKind.link) return null;
  final link = AppLink.parse(span.url);
  return link != null && link.kind == AppLinkKind.note ? link.target : null;
}

/// The ids of the Notes [text] links as app links (ADR 0046), in the
/// order first linked, each once.
List<String> linkedNotes(String text) {
  final out = <String>[];
  _walk(text, (span) {
    if (_noteOf(span) case final id? when !out.contains(id)) out.add(id);
    return true;
  });
  return out;
}

/// [text] with every app link to a Note not in [read] made plain text,
/// its label's words kept (#294, Q691), and whether one was: the answer
/// may name only the Notes the model read in this question, which also
/// leaves out any Hidden from AI or none that exists. A link's label is
/// read without links, so one that shows once its link is gone is
/// checked too. An answer without such a link stays as it is.
(String, bool) checkedAnswer(String text, List<String> read) {
  var out = text;
  var unchecked = false;
  while (true) {
    final cut = <(int, int, int, int)>[];
    _walk(out, (span) {
      final id = _noteOf(span);
      if (id == null) return true;
      if (!read.contains(id)) {
        cut.add((span.start, span.end, span.contentStart, span.contentEnd));
      }
      return false;
    });
    if (cut.isEmpty) return (out, unchecked);
    cut.sort((a, b) {
      if (a.$1 != b.$1) return a.$1.compareTo(b.$1);
      if (a.$2 != b.$2) return a.$2.compareTo(b.$2);
      if (a.$3 != b.$3) return a.$3.compareTo(b.$3);
      return a.$4.compareTo(b.$4);
    });
    for (final (start, end, labelStart, labelEnd) in cut.reversed) {
      out =
          '${out.substring(0, start)}'
          '${out.substring(labelStart, labelEnd)}'
          '${out.substring(end)}';
    }
    unchecked = true;
  }
}

/// The arguments of a call as the tool takes them: a `read_note` that
/// names its Note as `note`, the key of `read_attachment_text`, and gives
/// no `id`, reads it by `id`; an `id` given wins (#315).
Object? askMended(String name, Object? args) {
  if (name != 'read_note' || args is! Map || args.containsKey('id')) {
    return args;
  }
  if (!args.containsKey('note')) return args;
  final out = <String, Object?>{
    for (final MapEntry(:key, :value) in args.entries) '$key': value,
  };
  out['id'] = out.remove('note');
  return out;
}

/// The Note [call] read in full, as [output] handed it out: the id that
/// `read_note` or `read_attachment_text` was given, when it answered
/// without an error. A tool that only names a Note, such as
/// `read_check_offs`, reads none. The one rule for what counts as read,
/// for the check of the answer's links (#294) and for how many Notes the
/// question has read so far (#317).
String? askNoteRead(AskToolCall call, AskToolOutput output) {
  final key = switch (call.name) {
    'read_note' => 'id',
    'read_attachment_text' => 'note',
    _ => null,
  };
  if (key == null || output.isError) return null;
  final args = call.args;
  final id = args is Map ? args[key] : null;
  return id is String && id.startsWith('note:') ? id : null;
}

/// The ids of Notes [output] hands out: every text of its JSON that has a
/// Note's form (`note:…`); none for an error (obf-1345). As the desktop
/// core's `note_ids_in`.
List<String> _noteIdsIn(AskToolOutput output) {
  final ids = <String>[];
  void walk(Object? value) {
    switch (value) {
      case final String s when s.startsWith('note:'):
        ids.add(s);
      case final List<Object?> all:
        all.forEach(walk);
      case final Map<String, Object?> all:
        all.values.forEach(walk);
    }
  }

  if (output.isError) return ids;
  for (final text in output.content) {
    try {
      walk(jsonDecode(text));
    } on FormatException {
      continue;
    }
  }
  return ids;
}

/// The ids of the Notes `find_notes` or `list_new` showed in [output],
/// in order; none for another tool or an error.
List<String> _notesShown(AskToolCall call, AskToolOutput output) {
  if (output.isError ||
      (call.name != 'find_notes' && call.name != 'list_new')) {
    return const [];
  }
  Object? parsed;
  try {
    parsed = jsonDecode(output.text);
  } on FormatException {
    return const [];
  }
  final notes = parsed is Map ? parsed['notes'] : null;
  return [
    if (notes is List)
      for (final n in notes)
        if (n is Map)
          if (n['id'] case final String id) id,
  ];
}

/// Asks [conversation] through [transport] until the model answers, the
/// tools it calls answered by [tools], an output for each call in order;
/// null from [tools] stops it ([AskFailure.stopped]). Throws an
/// [AskError] for a question without an answer.
Future<AskAnswer> runAsk(
  AskConversation conversation,
  AskTransport transport,
  List<AskToolOutput>? Function(List<AskToolCall> calls) tools,
) async {
  while (true) {
    final ProviderReply reply;
    try {
      reply = await transport.post(conversation.request());
    } on Exception catch (e) {
      throw AskError(AskFailure.network, message: '$e');
    }
    switch (conversation.take(reply)) {
      case AskAgain():
        continue;
      case AskCallsTools(:final calls):
        final outputs = tools(calls);
        if (outputs == null) throw const AskError(AskFailure.stopped);
        conversation.answer([
          for (final (i, call) in calls.indexed)
            if (i < outputs.length) (call, outputs[i]),
        ]);
      case AskAnswered(:final answer):
        return answer;
    }
  }
}

/// Ask on this Device (ADR 0063): the question goes to this Device's own
/// bot, and the tools are answered from this store.
extension AskOnDevice on Store {
  /// Asks [conversation] through [transport], every tool answered here
  /// by [AskTools.askTool] on this Device's clock [wall], the guide in
  /// the conversation's language. [progress]
  /// hears how many Notes the model read so far ([askNoteRead]) before
  /// and after each round of tools (#317); false from it stops the
  /// question there ([AskFailure.stopped]). Throws an [AskError] for a
  /// question without an answer. An AI Task the model opened and left
  /// without a change is declined ([AiTask.dropEmptyAiTask]) unless one
  /// waited before, as on the desktop (obf-1288).
  Future<AskAnswer> ask(
    AskConversation conversation,
    AskTransport transport,
    WallClock wall, {
    bool Function(int read)? progress,
  }) async {
    final before = aiTask;
    try {
      return await _askHere(conversation, transport, wall, progress);
    } finally {
      if (before == null) {
        if (aiTask case final task?) dropEmptyAiTask(task);
      }
    }
  }

  Future<AskAnswer> _askHere(
    AskConversation conversation,
    AskTransport transport,
    WallClock wall,
    bool Function(int read)? progress,
  ) {
    final read = <String>[];
    final shown = <String>[];
    bool goesOn() => progress?.call(read.length) ?? true;
    return runAsk(conversation, transport, (calls) {
      if (!goesOn()) return null;
      final outputs = askCalls(
        calls,
        wall,
        language: conversation.language,
        mayChange: conversation.mayChange,
        read: read,
        shown: shown,
      );
      return goesOn() ? outputs : null;
    });
  }

  /// The outputs of the tool [calls], in order ([AskTools.askTool]), the
  /// guide in [language]. [read] holds the Notes read in the question
  /// ([askNoteRead]) and [shown] those a tool that reads handed out
  /// ([_noteIdsIn]), each call's added as it is answered: a change of a Note in
  /// neither nor drafted on in the AI Task does nothing, the model told
  /// to read it first (obf-1345). As the desktop core's `ask_calls`.
  List<AskToolOutput> askCalls(
    List<AskToolCall> calls,
    WallClock wall, {
    String language = 'en',
    bool mayChange = false,
    List<String>? read,
    List<String>? shown,
  }) {
    final outputs = <AskToolOutput>[];
    for (final call in calls) {
      final output = askTool(
        call.name,
        call.args,
        wall,
        language: language,
        mayChange: mayChange,
        read: read == null ? null : [...read, ...?shown],
      );
      if (read != null) {
        if (askNoteRead(call, output) case final id? when !read.contains(id)) {
          read.add(id);
        }
      }
      if (shown != null && !askChangeToolNames.contains(call.name)) {
        for (final id in _noteIdsIn(output)) {
          if (!shown.contains(id)) shown.add(id);
        }
      }
      outputs.add(output);
    }
    return outputs;
  }
}
