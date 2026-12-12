/// 关系文案：一套话术覆盖伴侣、家人、朋友。
///
/// 设计原则：
/// 1. 不使用「监督 / 监督者 / 被监督」这类职位口吻——它只对家长成立，
///    情侣和朋友看到会错位。统一改用「约定 / 陪着 / 一起」。
/// 2. 差异只体现在「我在这段关系的哪一端」，而不是我是什么身份。
/// 3. 新增关系类型时，只需要在这里补一行，UI 无需改动。
library;

/// 关系类型：couple 情侣 / family 家人 / friend 朋友
const String bondTypeCouple = 'couple';
const String bondTypeFamily = 'family';
const String bondTypeFriend = 'friend';

/// 关系卡片上的一句话：已经包含对方昵称，直接展示即可。
String bondRelationLabel(String? bondType, String? role, String? peerName) {
  final peer = (peerName == null || peerName.trim().isEmpty) ? '对方' : peerName.trim();
  final isOwner = role == 'owner';
  switch (bondType) {
    case bondTypeFamily:
      return isOwner ? '我陪着 $peer' : '$peer 陪着我';
    case bondTypeFriend:
      return '和 $peer 一起自律';
    case bondTypeCouple:
    default:
      return '与 $peer 的约定';
  }
}

/// 关系类型的中性名字：用在新建菜单、卡片角标、空态说明里。
String bondTypeLabel(String? bondType) {
  switch (bondType) {
    case bondTypeFamily:
      return '家人';
    case bondTypeFriend:
      return '朋友';
    case bondTypeCouple:
    default:
      return '伴侣';
  }
}

/// 我在这一段关系里能做什么。用于详情页的一句话说明。
String bondRoleHint(String? bondType, String? role, {bool isKidSession = false}) {
  final isOwner = role == 'owner';
  if (bondType == bondTypeFamily) {
    if (isOwner) return '约定由你设定，对方确认后生效；你能奖励时间和查看状态，锁只在对方设备上。';
    return isKidSession
        ? '你可以确认约定、申请兑换；规则由家长设定。'
        : '你可以确认约定、申请兑换；规则由发起的一方设定。';
  }
  return isOwner
      ? '你先提出约定，等对方确认后一起开始；双方都能设定和奖励时间。'
      : '对方先提出了约定，确认后一起开始；你也可以提出新的约定。';
}

/// 空状态文案：不预设关系类型，也不预设我是家长。
const String bondEmptyTitle = '还没有一起自律的约定';
const String bondEmptySubtitle = '和伴侣、家人或朋友约定一件事，互相看得见进度';
