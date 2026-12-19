class Roles {
  static const owner = 'owner';
  static const moderator = 'moderator';
  static const member = 'member';
}

bool canModerate(String? role) => role == Roles.owner || role == Roles.moderator;

const reactionEmojis = ['👍', '❤️', '😂', '😮', '😢', '🔥'];
const messageLimit = 4000;

/// Mirrors GIF_URL_PATTERN in packages/shared: a message that is only a Giphy media URL.
final gifUrlRegex = RegExp(
  r'^https://media\d*\.giphy\.com/\S+\.(gif|webp)(\?\S*)?$',
  caseSensitive: false,
);

class AppUser {
  final String id;
  final String username;
  const AppUser(this.id, this.username);
}

class Session {
  final String token;
  final String userId;
  final String username;
  const Session(this.token, this.userId, this.username);
}

class ServerInfo {
  final String id;
  final String name;
  final String role;
  final String inviteCode;
  const ServerInfo(this.id, this.name, this.role, this.inviteCode);

  factory ServerInfo.fromJson(Map<String, dynamic> j) => ServerInfo(
        j['id'] as String,
        j['name'] as String,
        (j['role'] as String?) ?? Roles.member,
        (j['inviteCode'] as String?) ?? '',
      );
}

class ChannelLast {
  final String username;
  final String content;
  final bool hasImage;
  final int createdAt;
  const ChannelLast(this.username, this.content, this.hasImage, this.createdAt);

  factory ChannelLast.fromJson(Map<String, dynamic> j) => ChannelLast(
        (j['username'] as String?) ?? '',
        (j['content'] as String?) ?? '',
        (j['hasImage'] as bool?) ?? false,
        (j['createdAt'] as num?)?.toInt() ?? 0,
      );
}

class ChannelInfo {
  final String id;
  final String serverId;
  final String name;
  final ChannelLast? last;
  final int unread;
  final bool isDm;
  const ChannelInfo(this.id, this.serverId, this.name, {this.last, this.unread = 0, this.isDm = false});

  factory ChannelInfo.fromJson(Map<String, dynamic> j) => ChannelInfo(
        j['id'] as String,
        j['serverId'] as String,
        j['name'] as String,
        last: j['last'] is Map ? ChannelLast.fromJson((j['last'] as Map).cast<String, dynamic>()) : null,
        unread: (j['unread'] as num?)?.toInt() ?? 0,
      );

  ChannelInfo withUnread(int n) => ChannelInfo(id, serverId, name, last: last, unread: n, isDm: isDm);
}

class Member {
  final String userId;
  final String username;
  final String role;
  final int joinedAt;
  final int lastSeen; // ms since epoch, 0 = never

  const Member(this.userId, this.username, this.role, [this.joinedAt = 0, this.lastSeen = 0]);

  factory Member.fromJson(Map<String, dynamic> j) => Member(
        j['userId'] as String,
        j['username'] as String,
        j['role'] as String,
        (j['joinedAt'] as num?)?.toInt() ?? 0,
        (j['lastSeen'] as num?)?.toInt() ?? 0,
      );

  Member withRole(String r) => Member(userId, username, r, joinedAt, lastSeen);

  /// The app polls every ~12 s while open, so 60 s without contact means offline.
  bool get online => lastSeen > 0 && DateTime.now().millisecondsSinceEpoch - lastSeen < 60000;
}

class PollOption {
  final String text;
  final List<String> votes; // user ids
  const PollOption(this.text, this.votes);
}

class Poll {
  final bool multi;
  final List<PollOption> options;
  const Poll(this.multi, this.options);

  factory Poll.fromJson(Map<String, dynamic> j) => Poll(
        (j['multi'] as bool?) ?? false,
        ((j['options'] as List?) ?? const [])
            .map((o) => PollOption(
                  (o as Map)['text'].toString(),
                  ((o['votes'] as List?) ?? const []).map((v) => v.toString()).toList(),
                ))
            .toList(),
      );

  int get totalVoters => options.expand((o) => o.votes).toSet().length;
}

/// A direct-message conversation. Opened like a channel (serverId is empty).
class DmInfo {
  final String id;
  final String userId;
  final String username;
  final ChannelLast? last;
  final int unread;
  const DmInfo(this.id, this.userId, this.username, {this.last, this.unread = 0});

  factory DmInfo.fromJson(Map<String, dynamic> j) => DmInfo(
        j['id'] as String,
        j['userId'] as String,
        j['username'] as String,
        last: j['last'] is Map ? ChannelLast.fromJson((j['last'] as Map).cast<String, dynamic>()) : null,
        unread: (j['unread'] as num?)?.toInt() ?? 0,
      );

  ChannelInfo asChannel() => ChannelInfo(id, '', username, last: last, unread: unread, isDm: true);
}

class InviteInfo {
  final String code;
  final int createdAt;
  final int? expiresAt;
  final int? maxUses;
  final int uses;
  const InviteInfo(this.code, this.createdAt, this.expiresAt, this.maxUses, this.uses);

  factory InviteInfo.fromJson(Map<String, dynamic> j) => InviteInfo(
        j['code'] as String,
        (j['createdAt'] as num?)?.toInt() ?? 0,
        (j['expiresAt'] as num?)?.toInt(),
        (j['maxUses'] as num?)?.toInt(),
        (j['uses'] as num?)?.toInt() ?? 0,
      );
}

class ReplyRef {
  final String id;
  final String username;
  final String content;
  final bool deleted;
  const ReplyRef(this.id, this.username, this.content, this.deleted);

  factory ReplyRef.fromJson(Map<String, dynamic> j) => ReplyRef(
        j['id'].toString(),
        (j['username'] as String?) ?? '',
        (j['content'] as String?) ?? '',
        (j['deleted'] as bool?) ?? false,
      );
}

class ChatMessage {
  final String id;
  final String userId;
  final String username;
  final String content;
  final int createdAt;
  final int? editedAt;
  final List<String> mentions;
  final Map<String, List<String>> reactions;
  final ReplyRef? replyTo;
  final Poll? poll;

  /// When the message was pinned, or null.
  final int? pinnedAt;

  /// True for a message this device just sent that the server has not confirmed yet.
  final bool pending;

  const ChatMessage({
    required this.id,
    required this.userId,
    required this.username,
    required this.content,
    required this.createdAt,
    this.editedAt,
    this.mentions = const [],
    this.reactions = const {},
    this.replyTo,
    this.poll,
    this.pinnedAt,
    this.pending = false,
  });

  factory ChatMessage.fromJson(Map<String, dynamic> j) {
    final rawReactions = (j['reactions'] as Map?) ?? const {};
    return ChatMessage(
      id: j['id'] as String,
      userId: j['userId'] as String,
      username: j['username'] as String,
      content: (j['content'] as String?) ?? '',
      createdAt: (j['createdAt'] as num?)?.toInt() ?? 0,
      editedAt: (j['editedAt'] as num?)?.toInt(),
      mentions: ((j['mentions'] as List?) ?? const []).map((e) => e.toString()).toList(),
      reactions: {
        for (final e in rawReactions.entries)
          e.key.toString(): ((e.value as List?) ?? const []).map((u) => u.toString()).toList(),
      },
      replyTo: j['replyTo'] is Map ? ReplyRef.fromJson((j['replyTo'] as Map).cast<String, dynamic>()) : null,
      poll: j['poll'] is Map ? Poll.fromJson((j['poll'] as Map).cast<String, dynamic>()) : null,
      pinnedAt: (j['pinnedAt'] as num?)?.toInt(),
    );
  }

  ChatMessage withReactions(Map<String, List<String>> r) => ChatMessage(
        id: id,
        userId: userId,
        username: username,
        content: content,
        createdAt: createdAt,
        editedAt: editedAt,
        mentions: mentions,
        reactions: r,
        replyTo: replyTo,
        poll: poll,
        pinnedAt: pinnedAt,
      );
}

class LinkPreview {
  final String url;
  final String? title;
  final String? description;
  final String? image;
  final String? siteName;
  final String? videoUrl;
  final String? embedUrl;
  final int? width;
  final int? height;
  final bool sensitive;

  const LinkPreview({
    required this.url,
    this.title,
    this.description,
    this.image,
    this.siteName,
    this.videoUrl,
    this.embedUrl,
    this.width,
    this.height,
    this.sensitive = false,
  });

  factory LinkPreview.fromJson(Map<String, dynamic> j) => LinkPreview(
        url: j['url'] as String,
        title: j['title'] as String?,
        description: j['description'] as String?,
        image: j['image'] as String?,
        siteName: j['siteName'] as String?,
        videoUrl: j['videoUrl'] as String?,
        embedUrl: j['embedUrl'] as String?,
        width: (j['width'] as num?)?.toInt(),
        height: (j['height'] as num?)?.toInt(),
        sensitive: (j['sensitive'] as bool?) ?? false,
      );

  bool get hasContent => title != null || image != null || videoUrl != null || embedUrl != null;
}

class GifResult {
  final String id;
  final String title;
  final String url;
  final String still;
  final int width;
  final int height;
  const GifResult(this.id, this.title, this.url, this.still, this.width, this.height);

  factory GifResult.fromJson(Map<String, dynamic> j) => GifResult(
        j['id'].toString(),
        (j['title'] as String?) ?? '',
        j['url'] as String,
        j['still'] as String,
        (j['width'] as num?)?.toInt() ?? 0,
        (j['height'] as num?)?.toInt() ?? 0,
      );
}

class GifPage {
  final List<GifResult> gifs;
  final int? next;
  const GifPage(this.gifs, this.next);
}

/// Thrown for every failed API call. [code] is the server's error code, or "network".
class ApiException implements Exception {
  final String code;
  final int status;
  const ApiException(this.code, this.status);
  @override
  String toString() => 'ApiException($code, $status)';
}

/// How far a member has read a channel (timestamp of the newest message they saw).
class ReadMark {
  final String userId;
  final String username;
  final int upTo;
  const ReadMark(this.userId, this.username, this.upTo);

  factory ReadMark.fromJson(Map<String, dynamic> j) =>
      ReadMark(j['userId'].toString(), (j['username'] as String?) ?? '', (j['upTo'] as num?)?.toInt() ?? 0);
}
