"""语音助手：单轮指令解析。

设计原则：
1. 只解析、不执行。所有写操作必须由前端把结果摆给用户确认后，再调既有业务接口。
2. LLM 只负责「把一句话变成结构化意图」，业务校验（每日上限、余额、归属）仍走原逻辑。
3. 未配置 AI key 或调用失败时降级为关键词规则，功能不空转。
"""

import asyncio
import json
import logging
import re
import time
from typing import Any, Optional

import httpx
from fastapi import APIRouter, Depends, HTTPException, Request, status
from pydantic import BaseModel, Field
from sqlalchemy.orm import Session

from app.core.config import settings
from app.crud.child import get_child_by_id, get_children_by_parent
from app.crud.habit import count_today_by_type, get_or_create_habit, habit_to_dict
from app.crud.reward import get_reward_configs_by_parent
from app.crud.task import get_check_reward_config, get_tasks_by_parent
from app.db.session import get_db
from app.middleware.auth import get_current_parent_user, get_request_child_id, get_request_role
from app.services.assistant_memory import store as memory
from app.services.assistant_policy import (
    apply_aliases,
    is_kid_role,
    is_score_adjust_step,
    refuse_kid_score_adjust,
)

logger = logging.getLogger(__name__)
router = APIRouter(prefix="/api/assistant", tags=["assistant"])

VALID_INTENTS = {
    "check_in",
    "adjust_score",
    "exchange_reward",
    "start_tomato",
    "query_today",
    "unknown",
}
CHECK_TYPES = ("homework", "snack", "mood", "companion")
CHECK_TYPE_LABEL = {
    "homework": "作业专注",
    "snack": "零食记录",
    "mood": "情绪日记",
    "companion": "亲子陪伴",
}

INTENT_TITLE = {
    "check_in": "记录一次打卡",
    "adjust_score": "调整星星",
    "exchange_reward": "兑换奖励",
    "start_tomato": "开始专注",
    "query_today": "今天的情况",
    "unknown": "还没听懂",
}

SYSTEM_PROMPT = """你是「小成长星」儿童成长激励 App 里的语音助手，名字叫小星。
用户（家长或孩子）会说一句话，你要判断他想做什么，输出**严格 JSON**。

可选意图 intent：
- check_in：报告完成了某件事，想打卡（孩子说"我作业写完啦"）
- adjust_score：家长要给孩子加星/扣星（"给小宝加5颗星，因为收拾了玩具"）
- exchange_reward：孩子想用星星换奖励（"我想换看动画片"）
- start_tomato：想开始专注计时（"我要专注25分钟"）
- query_today：问今天的情况（"今天打卡几次了""我还有多少星星"）
- unknown：听不懂，或和本 App 无关

输出字段：
{
  "intent": "上面六个之一",
  "child_id": 数字或null,
  "task_id": 数字或null,
  "reward_id": 数字或null,
  "check_type": "homework|snack|mood|companion" 或 null,
  "score_delta": 数字或0,
  "minutes": 数字或0,
  "content": "对孩子原话的简短转述，20字内",
  "say": "给小星的一句回应，15字内，儿童友好、不油腻。注意：用户还没点确认，所以只能说邀请/询问语气（「要记下来吗」），绝不能说「已经加上了/已记录」这种已完成的话",
  "confidence": 0到1之间的小数
}

硬性规则：
- task_id / reward_id / child_id 只能从下面给出的清单里选，**绝不能编造**。没有匹配就填 null。
- **最重要**：task_id 必须和用户说的内容语义相关。孩子常说的是口语（"我刷完牙了"对应"自己刷牙"、"读了本书"对应"阅读绘本"），要按语义去匹配，不要因为字面不同就放弃；但清单里确实没有对应任务时，task_id 一律填 null，宁可留空也绝不能随便挑一条凑数。
- 孩子说完成作业、写字、读书 → intent=check_in，check_type=homework，并尽量匹配清单里的任务 id。
- 说吃零食、喝奶 → check_type=snack；说心情、开心难过 → check_type=mood；说陪玩、亲子 → check_type=companion。
- 家长说"加N颗星/扣N颗星/奖励N分" → adjust_score，score_delta 为正或负的具体数字。
- 说"换/兑换某个奖励" → exchange_reward，reward_id 取清单里最接近的一个。
- 没说时长就填 25（番茄默认）。
- 只要一句话里没有明确要做的事，就 intent=unknown，不要硬猜。
- 只输出 JSON 本身，不要 markdown 代码块，不要解释。
"""


class AssistantParseRequest(BaseModel):
    text: str = Field(..., min_length=1, max_length=200)
    child_id: Optional[int] = None
    role: str = "parent"  # parent | kid


class AssistantLearnRequest(BaseModel):
    phrase: str = Field(..., min_length=1, max_length=30)
    target: str = Field(..., min_length=1, max_length=40)


class AssistantRememberRequest(BaseModel):
    summary: str = ""
    applied: bool = True


class AssistantExecuteHint(BaseModel):
    """仅用于文档展示，实际执行走既有业务接口。"""

    endpoint: str
    method: str = "POST"



def _confirm_say(say: str, fallback: str) -> str:
    """确认前的口头回应必须是询问语气，不能听起来已经做完了。"""
    text = (say or "").strip()
    if not text:
        return fallback
    completed = ("已经", "已记录", "加上了", "加星啦", "记好啦", "已经到账")
    if any(token in text for token in completed):
        return fallback
    if "专注" in text and text.startswith("开始") and "吗" not in text:
        return fallback
    return text

def _money(v: Any) -> float:
    try:
        return round(float(v or 0), 1)
    except Exception:
        return 0.0


def _score_text(delta: float) -> str:
    if delta > 0:
        return f"+{delta:g} 星"
    if delta < 0:
        return f"{delta:g} 星"
    return ""


def _normalize_text(text: str) -> str:
    return re.sub(r"\s+", " ", (text or "").strip())


def _build_context(db: Session, user, child_id: Optional[int], strict: bool = True) -> dict:
    children = get_children_by_parent(db, user.id)
    if not children:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="还没有儿童档案，先去添加一个吧")

    current = None
    if child_id is not None:
        current = get_child_by_id(db, child_id)
        if not current or current.parent_id != user.id:
            if strict:
                raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="儿童不存在")
            current = None
    if current is None:
        current = children[0]

    tasks = [t for t in get_tasks_by_parent(db, user.id) if getattr(t, "is_active", True)]
    rewards = [r for r in get_reward_configs_by_parent(db, user.id) if getattr(r, "is_active", True)]

    return {
        "children": children,
        "current": current,
        "tasks": tasks,
        "rewards": rewards,
    }


def _context_prompt(ctx: dict) -> str:
    lines = ["孩子清单："]
    for c in ctx["children"]:
        gender = {"male": "男", "female": "女"}.get(getattr(c, "gender", ""), "")
        age = getattr(c, "age", None)
        meta = "，".join(x for x in [gender, f"{age}岁" if age else ""] if x)
        lines.append(
            f"- id={c.id} {c.name}（{meta or '未知'}，可用 {_money(c.available_score):g} 星）"
        )

    lines.append("\n任务清单（打卡用，task_id 只能从这里选）：")
    if ctx["tasks"]:
        for t in ctx["tasks"]:
            owner = getattr(t, "child_id", None)
            owner_text = f"，仅限孩子id={owner}" if owner else "，所有孩子通用"
            lines.append(
                f"- task_id={t.id} 任务名「{t.task_name}」，完成 +{_money(t.reward_score):g} 星{owner_text}"
            )
    else:
        lines.append("- 暂无任务")

    lines.append("\n奖励清单（兑换用，reward_id 只能从这里选）：")
    if ctx["rewards"]:
        for r in ctx["rewards"]:
            cost = getattr(r, "required_score", None)
            if cost is None:
                cost = getattr(r, "score_cost", 0)
            lines.append(f"- reward_id={r.id} 奖励名「{r.reward_name}」，需 {_money(cost):g} 星")
    else:
        lines.append("- 暂无奖励")

    cur = ctx["current"]
    lines.append(f"\n当前操作对象：id={cur.id} {cur.name}")
    return "\n".join(lines)


async def _call_llm(context_text: str, user_text: str) -> Optional[str]:
    if not settings.AI_API_KEY:
        return None
    url = settings.AI_BASE_URL.rstrip("/") + "/v1/messages"
    headers = {
        "content-type": "application/json",
        "x-api-key": settings.AI_API_KEY,
        "authorization": f"Bearer {settings.AI_API_KEY}",
        "anthropic-version": "2023-06-01",
    }
    payload = {
        "model": settings.AI_MODEL,
        "max_tokens": 600,
        "temperature": 0.1,
        "system": SYSTEM_PROMPT,
        "messages": [
            {"role": "user", "content": f"{context_text}\n\n用户说：{user_text}"},
        ],
    }
    async with httpx.AsyncClient(timeout=settings.AI_TIMEOUT_SECONDS) as client:
        resp = await client.post(url, json=payload, headers=headers)
        resp.raise_for_status()
        data = resp.json()

    # 兼容带 thinking block 的返回，只取正文
    parts = [b.get("text", "") for b in data.get("content", []) if b.get("type") == "text"]
    text = "".join(parts).strip()
    return text or None


def _extract_json(text: Optional[str]) -> Optional[dict]:
    if not text:
        return None
    raw = text.strip()
    raw = re.sub(r"^```(?:json)?", "", raw).strip()
    raw = re.sub(r"```$", "", raw).strip()
    for candidate in (raw, *_find_json_blocks(raw)):
        try:
            obj = json.loads(candidate)
            if isinstance(obj, dict):
                return obj
        except Exception:
            continue
    return None


def _find_json_blocks(text: str):
    depth = 0
    start = -1
    for i, ch in enumerate(text):
        if ch == "{":
            if depth == 0:
                start = i
            depth += 1
        elif ch == "}":
            depth -= 1
            if depth == 0 and start >= 0:
                yield text[start : i + 1]
                start = -1


QUERY_KEYWORDS = (
    "表现", "怎么样", "如何", "情况", "汇总", "总结", "多少星", "几颗星",
    "几次", "打卡", "今天做了", "今天干", "今日", "进度", "统计", "还剩",
)

EXCHANGE_VERBS = ("换", "兑换", "想要", "我要", "我想", "能看", "可以看", "玩一会儿")


def _match_reward(text: str, ctx: dict):
    """从用户话语里匹配奖励：整名命中 > 去后缀核心词命中。"""
    for r in ctx["rewards"]:
        name = (r.reward_name or "").strip()
        if name and name in text:
            return r
    for r in ctx["rewards"]:
        name = (r.reward_name or "").strip()
        core = re.sub(r"(一集|30分钟|半小时|一个|一次|时间|动画片|游戏)$", "", name)
        if len(core) >= 2 and core in text:
            return r
    return None


def _rule_parse(text: str, ctx: dict) -> dict:
    """离线兜底解析：覆盖常见口语，保证 AI 不可用时功能不空转。"""
    raw_text = text

    # 1. 加/扣星（含中文数字）
    cn = {"一": 1, "二": 2, "三": 3, "四": 4, "五": 5, "六": 6, "七": 7, "八": 8, "九": 9, "十": 10}
    def num(m):
        return int(m.group(2)) if m.group(2) else cn.get(m.group(1), 1)

    minus_match = re.search(r"(扣|减|少|去掉)[^\d一二三四五六七八九十]{0,3}([\d一二三四五六七八九十]?)\s*(颗|个)?星", text)
    plus_match = re.search(r"(加|奖|奖励|多给|增加)[^\d一二三四五六七八九十]{0,3}([\d一二三四五六七八九十]?)\s*(颗|个)?星", text)
    if minus_match:
        return {"intent": "adjust_score", "score_delta": -num(minus_match),
                "content": raw_text, "say": "要扣掉几颗星呀？", "confidence": 0.75}
    if plus_match:
        return {"intent": "adjust_score", "score_delta": num(plus_match),
                "content": raw_text, "say": "要加几颗星呀？", "confidence": 0.75}

    # 2. 专注计时
    if any(k in text for k in ("番茄", "专注", "计时", "集中")):
        m = re.search(r"(\d+)\s*分钟", text)
        return {"intent": "start_tomato", "minutes": int(m.group(1)) if m else 25,
                "content": raw_text, "say": "要开始专注计时吗？", "confidence": 0.7}

    # 3. 查询今天（"今天表现怎么样"这类，优先于打卡）
    if any(k in text for k in QUERY_KEYWORDS) and not any(k in text for k in ("我要", "我想", "帮我", "换")):
        return {"intent": "query_today", "content": raw_text,
                "say": "我看看今天的情况", "confidence": 0.7}

    # 4. 兑换奖励（"我要看动画片""我想换买玩具"）
    if any(v in text for v in EXCHANGE_VERBS) or "换" in text:
        reward = _match_reward(text, ctx)
        return {"intent": "exchange_reward", "reward_id": reward.id if reward else None,
                "content": raw_text,
                "say": "想换哪个奖励呀？" if not reward else "确认要兑换吗？",
                "confidence": 0.65 if reward else 0.4}

    # 5. 打卡：任务语义匹配 + 类型兜底
    check_type = _guess_check_type(text)
    task_id = None
    task = None
    for t in ctx["tasks"]:
        if _task_relevant(t.task_name, text):
            task = t
            task_id = t.id
            check_type = check_type or task_type_to_check_type(t.task_type) or _guess_check_type(t.task_name or "")
            break

    if check_type or task_id:
        return {
            "intent": "check_in",
            "task_id": task_id,
            "check_type": check_type,
            "content": raw_text,
            "say": "要记下来吗？",
            "confidence": 0.7,
        }

    return {"intent": "unknown", "content": raw_text, "say": "我还不太懂，再说一次？", "confidence": 0.2}


def task_type_to_check_type(task_type: Optional[str]) -> Optional[str]:
    """任务自身的 task_type 多为 check（表示打卡类任务），不能拿来当打卡类型。"""
    if not task_type:
        return None
    t = str(task_type).strip().lower()
    return t if t in CHECK_TYPES else None


TYPE_KEYWORDS = {
    "homework": ("作业", "写字", "读书", "阅读", "绘本", "复习", "背书", "功课", "刷题"),
    "snack": ("零食", "糖果", "饼干", "喝奶", "吃"),
    "mood": ("心情", "开心", "难过", "生气", "委屈"),
    "companion": ("陪我", "一起玩", "亲子", "讲故事", "陪玩", "户外", "公园"),
}

# 孩子口语和任务名之间常见的说法差异，用于把「刷完牙了」对到「自己刷牙」
TASK_ALIASES = {
    "刷牙": ("刷牙", "刷完牙", "漱口", "牙刷"),
    "洗脸": ("洗脸", "洗把脸"),
    "作业": ("作业", "功课", "做题", "写字", "写完"),
    "绘本": ("绘本", "读书", "看书", "阅读", "读完"),
    "书包": ("书包",),
    "房间": ("房间", "屋子", "收拾屋", "打扫"),
    "玩具": ("玩具",),
    "起床": ("起床", "起来", "爬起来"),
    "早睡": ("早睡", "睡觉", "上床", "躺下"),
    "家务": ("家务", "洗碗", "扫地", "擦桌", "拖地"),
    "户外": ("户外", "公园", "跑步", "跳绳", "出去玩", "晒太阳"),
    "琴": ("琴", "练琴", "钢琴"),
    "打扫": ("打扫", "大扫除", "扫地"),
}


def _guess_check_type(text: str) -> Optional[str]:
    for t, kws in TYPE_KEYWORDS.items():
        if any(k in text for k in kws):
            return t
    return None


def _task_relevant(name: str, text: str) -> bool:
    """任务名与用户话语是否语义相关：整名命中、两字片段重叠，或同义词命中。"""
    name = (name or "").strip()
    if not name:
        return False
    if name in text:
        return True
    for i in range(len(name) - 1):
        if name[i : i + 2] in text:
            return True
    for key, aliases in TASK_ALIASES.items():
        if key in name and any(a in text for a in aliases):
            return True
    return False


def _pick_child_by_text(text: str, ctx: dict):
    for c in ctx["children"]:
        if c.name and c.name in text:
            return c
    return None


# ---------------------------------------------------------------- 记忆相关

REPEAT_PHRASES = ("再来一次", "同上", "和刚才一样", "还来一次", "再记一次", "跟上次一样", "重复一下")

# 「不是阅读，是练琴」这类句子里的纠正意图
_CORRECTION_RE = re.compile(r"(?:不是|不叫|我说的是|应该是)\s*([^\s，,。！!？?]{2,8})[^\u4e00-\u9fa5]{0,3}(?:是|叫|而是)\s*([^\s，,。！!？?]{2,10})")


def _learn_from_correction(text: str, parent_id: int) -> None:
    """「不是A是B」→ 记住 A 应该对应 B。"""
    m = _CORRECTION_RE.search(text)
    if not m:
        return
    wrong, right = m.group(1).strip(), m.group(2).strip()
    if not wrong or not right or wrong == right:
        return
    memory.learn_alias(parent_id, wrong, right)


# ---------------------------------------------------------------- 多步解析

_CLAUSE_SPLIT_RE = re.compile(r"(?:然后|接着|顺便|另外|还有|以及|，|,|；|;|。|、)")
# 「记一下再奖励3颗星」这种用「再」连接的复合句；「再一次/再次」不算
_RE_SPLIT = re.compile(r"再(?!次)")


def _split_clauses(text: str) -> list[str]:
    parts: list[str] = []
    for chunk in _CLAUSE_SPLIT_RE.split(text):
        for sub in _RE_SPLIT.split(chunk):
            sub = sub.strip(" 的了啦呀吧哦呢")
            if sub:
                parts.append(sub)
    return parts


def _task_score(name: str, text: str) -> int:
    """任务名与话语的匹配分：整名 3 分、同义词 2 分、两字片段 1 分（最多 2 分）。"""
    name = (name or "").strip()
    if not name:
        return 0
    score = 0
    if name in text:
        score += 3
    for key, aliases in TASK_ALIASES.items():
        if key in name and any(a in text for a in aliases):
            score += 2
            break
    hits = 0
    for i in range(len(name) - 1):
        if name[i : i + 2] in text:
            hits += 1
    score += min(hits, 2)
    return score


def _tasks_in_text(text: str, ctx: dict, child_id: Optional[int] = None, limit: int = 3):
    """一句话里提到的所有任务，按匹配分排序。"""
    scored = []
    for t in ctx["tasks"]:
        owner = getattr(t, "child_id", None)
        if child_id is not None and owner not in (None, child_id):
            continue
        s = _task_score(t.task_name, text)
        if s >= 2:
            scored.append((s, getattr(t, "id", 0), t))
    scored.sort(key=lambda x: (-x[0], x[1]))
    return [t for _, _, t in scored[:limit]]


def _rule_parse_multi(text: str, ctx: dict, child_id: Optional[int] = None) -> list[dict]:
    """把一句话拆成多个可执行步骤。

    规则层能覆盖「读绘本和练琴都记一下，再奖励 3 颗星」这类组合句；
    拆不出来时退回单步解析，保证不会比原来更差。
    """
    if any(p in text for p in REPEAT_PHRASES):
        return []  # 交给「重复上一次」逻辑

    steps: list[dict] = []

    # 1) 先看有没有加/扣星（可能出现在任意子句里）
    cn = {"一": 1, "二": 2, "三": 3, "四": 4, "五": 5, "六": 6, "七": 7, "八": 8, "九": 9, "十": 10}
    minus = re.search(r"(扣|减|少|去掉)[^\d一二三四五六七八九十]{0,3}([\d一二三四五六七八九十]?)\s*(颗|个)?星", text)
    plus = re.search(r"(加|奖|奖励|多给|增加)[^\d一二三四五六七八九十]{0,3}([\d一二三四五六七八九十]?)\s*(颗|个)?星", text)
    if minus or plus:
        m = minus or plus
        digits, cn_digit = m.group(2), m.group(1)
        value = int(digits) if digits and digits.isdigit() else cn.get(cn_digit, 1)
        steps.append(
            {
                "intent": "adjust_score",
                "score_delta": -value if minus else value,
                "content": text,
                "say": "要扣掉这几颗星吗？" if minus else f"要给{value}颗星吗？",
                "confidence": 0.75,
            }
        )

    # 2) 再找提到的事情（可多个）
    for task in _tasks_in_text(text, ctx, child_id):
        check_type = task_type_to_check_type(task.task_type) or _guess_check_type(task.task_name or "") or _guess_check_type(text)
        steps.append(
            {
                "intent": "check_in",
                "task_id": task.id,
                "check_type": check_type or "homework",
                "content": text,
                "say": "要记下来吗？",
                "confidence": 0.7,
            }
        )

    # 3) 专注计时 / 兑换 / 查询，只在前两步没命中时兜底
    if not steps:
        return []
    if any(k in text for k in ("番茄", "专注", "计时")):
        m = re.search(r"(\d+)\s*分钟", text)
        steps.append(
            {
                "intent": "start_tomato",
                "minutes": int(m.group(1)) if m else 25,
                "content": text,
                "say": "要开始专注吗？",
                "confidence": 0.65,
            }
        )
    return steps


def _memory_tip(last: Optional[dict], children: list) -> str:
    if not last:
        return ""
    name = ""
    cid = last.get("child_id")
    if cid is not None:
        for c in children:
            if getattr(c, "id", None) == cid:
                name = c.name or ""
                break
    text = (last.get("text") or "").strip()
    if not text:
        return ""
    when = "刚刚" if time.time() - float(last.get("ts") or 0) < 1800 else "上次"
    prefix = f"{when}你说「{text}」"
    if name:
        return f"{prefix}，我记的是 {name} 的事"
    return prefix


def _normalize(raw: dict, ctx: dict, text: str, db: Session, parent_id: int) -> dict:
    intent = str(raw.get("intent") or "unknown").strip().lower()
    if intent not in VALID_INTENTS:
        intent = "unknown"

    child = ctx["current"]
    named = _pick_child_by_text(text, ctx)
    if named is not None:
        child = named
    raw_child_id = raw.get("child_id")
    if isinstance(raw_child_id, (int, float)):
        for c in ctx["children"]:
            if c.id == int(raw_child_id):
                child = c
                break

    task_map = {t.id: t for t in ctx["tasks"]}
    reward_map = {r.id: r for r in ctx["rewards"]}

    try:
        confidence = float(raw.get("confidence") or 0)
    except Exception:
        confidence = 0.0
    confidence = max(0.0, min(1.0, confidence))

    result = {
        "intent": intent,
        "confidence": round(confidence, 2),
        "say": str(raw.get("say") or "").strip()[:40],  # 稍后用 _confirm_say 校正
        "child": {
            "id": child.id,
            "name": child.name,
            "available_score": _money(child.available_score),
        },
        "action": None,
        "title": INTENT_TITLE[intent],
        "subtitle": "",
        "score_text": "",
        "can_execute": False,
        "hint": "",
    }

    if intent == "unknown":
        result["say"] = result["say"] or "我还没听懂，换个说法试试？"
        result["hint"] = f"可以说「我作业写完啦」或者「给{child.name}加 5 颗星」"
        return result

    if intent == "check_in":
        task_id = raw.get("task_id")
        task = task_map.get(int(task_id)) if isinstance(task_id, (int, float)) else None
        # 模型偶尔会「就近挑一条」不相关的任务，这里做一次语义校验
        if task is not None and not _task_relevant(task.task_name, text):
            task = None
        if task is None:
            owner_ok = lambda t: getattr(t, "child_id", None) in (None, child.id)
            for t in ctx["tasks"]:
                if owner_ok(t) and _task_relevant(t.task_name, text):
                    task = t
                    break

        check_type = raw.get("check_type")
        if task is not None:
            check_type = task_type_to_check_type(task.task_type) or check_type
        if check_type not in CHECK_TYPES:
            check_type = _guess_check_type(text) or "homework"

        score = 0.0
        if task is not None:
            score = _money(task.reward_score)
        else:
            cfg = get_check_reward_config(db, parent_id, check_type)
            if cfg is not None:
                score = _money(getattr(cfg, "reward_score", 0))
        result["action"] = {
            "type": "check_in",
            "child_id": child.id,
            "task_id": task.id if task is not None else None,
            "task_name": task.task_name if task is not None else CHECK_TYPE_LABEL[check_type],
            "check_type": check_type,
            "content": str(raw.get("content") or text)[:100],
            "score": score,
        }
        result["subtitle"] = (
            f"{child.name} · {task.task_name}"
            if task is not None
            else f"{child.name} · {CHECK_TYPE_LABEL[check_type]}"
        )
        result["score_text"] = _score_text(score)
        result["can_execute"] = True
        result["say"] = result["say"] or f"要给{child.name}记一笔吗？"
        return result

    if intent == "adjust_score":
        try:
            delta = float(raw.get("score_delta") or 0)
        except Exception:
            delta = 0.0
        if delta == 0:
            m = re.search(r"(\d+)", text)
            delta = float(m.group(1)) if m else 0.0
        delta = max(-100.0, min(100.0, delta))
        if delta == 0:
            result["intent"] = "unknown"
            result["title"] = INTENT_TITLE["unknown"]
            result["say"] = "要加几颗星呀？"
            result["hint"] = f"可以说「给{child.name}加 5 颗星」"
            return result
        if delta < 0 and delta + _money(child.available_score) < 0:
            result["hint"] = "可用星星不够扣哦"
            result["can_execute"] = False
        else:
            result["can_execute"] = True
        result["action"] = {
            "type": "adjust_score",
            "child_id": child.id,
            "delta": delta,
            "reason": str(raw.get("content") or text)[:100],
        }
        result["subtitle"] = f"{child.name} · 当前 {_money(child.available_score):g} 星"
        result["score_text"] = _score_text(delta)
        result["say"] = result["say"] or ("要加几颗星吗？" if delta > 0 else "要扣星吗？")
        return result

    if intent == "exchange_reward":
        reward_id = raw.get("reward_id")
        reward = reward_map.get(int(reward_id)) if isinstance(reward_id, (int, float)) else None
        if reward is None:
            for r in ctx["rewards"]:
                if r.reward_name and r.reward_name in text:
                    reward = r
                    break
        if reward is None:
            result["intent"] = "unknown"
            result["title"] = INTENT_TITLE["unknown"]
            result["say"] = "想换哪个奖励呀？"
            result["hint"] = "可以说「我想换看一集动画片」"
            return result
        cost = _money(getattr(reward, "required_score", None) or getattr(reward, "score_cost", 0))
        enough = _money(child.available_score) >= cost
        result["action"] = {
            "type": "exchange_reward",
            "child_id": child.id,
            "reward_id": reward.id,
            "reward_name": reward.reward_name,
            "cost": cost,
        }
        result["subtitle"] = f"{child.name} · {reward.reward_name}"
        result["score_text"] = f"-{cost:g} 星"
        result["can_execute"] = enough
        result["hint"] = "" if enough else f"还差 {cost - _money(child.available_score):g} 星"
        result["say"] = result["say"] or ("星星够啦，要兑换吗？" if enough else "星星还不太够哦")
        return result

    if intent == "start_tomato":
        try:
            minutes = int(raw.get("minutes") or 25)
        except Exception:
            minutes = 25
        minutes = max(5, min(120, minutes))
        result["action"] = {
            "type": "start_tomato",
            "child_id": child.id,
            "minutes": minutes,
        }
        result["subtitle"] = f"{child.name} · 专注 {minutes} 分钟"
        result["can_execute"] = True
        result["say"] = result["say"] or f"要开始 {minutes} 分钟专注吗？"
        return result

    if intent == "query_today":
        counts = count_today_by_type(db, child.id)
        today_total = sum(counts.values()) if counts else 0
        result["action"] = {
            "type": "query_today",
            "child_id": child.id,
            "today_checks": today_total,
            "available_score": _money(child.available_score),
        }
        result["subtitle"] = f"{child.name} · 今日打卡 {today_total} 次 · 可用 {_money(child.available_score):g} 星"
        result["can_execute"] = False
        result["say"] = result["say"] or "今天也在一起努力呀"
        return result

    return result


# 极简内存缓存：同样的指令重复点击时不必再等 AI。key 含家长，避免串号。
_LLM_CACHE: dict[tuple[int, str], tuple[float, dict]] = {}
_LLM_CACHE_TTL = 300  # 5 分钟


def _cache_get(parent_id: int, text: str) -> Optional[dict]:
    hit = _LLM_CACHE.get((parent_id, text))
    if not hit:
        return None
    ts, value = hit
    if time.time() - ts > _LLM_CACHE_TTL:
        _LLM_CACHE.pop((parent_id, text), None)
        return None
    return value


def _memory_prompt(parent_id: int) -> str:
    snap = memory.snapshot(parent_id)
    lines = []
    recent = snap.get("recent") or []
    if recent:
        lines.append("最近几轮对话（越靠后越新）：")
        for r in recent[-3:]:
            applied = "已执行" if r.get("applied") else "未执行"
            lines.append(f"- 用户说「{r.get('text')}」→ {r.get('intent')}（{applied}）")
    aliases = snap.get("aliases") or {}
    if aliases:
        lines.append("用户纠正过的说法（必须遵守）：")
        for k, v in list(aliases.items())[:8]:
            lines.append(f"- 「{k}」指的是「{v}」")
    return "\n".join(lines)


def _apply_daily_limits(steps: list[dict], db: Session, parent_id: int) -> None:
    """执行前先自查每日上限：能在确认页提示的，就不要等用户点了才报错。"""
    counters: dict[tuple, int] = {}
    for s in steps:
        a = s.get("action")
        if not a or a.get("type") != "check_in":
            continue
        cid = a.get("child_id")
        ctype = a.get("check_type") or "homework"
        key = (cid, ctype)
        if key not in counters:
            try:
                counters[key] = int(count_today_by_type(db, cid).get(ctype, 0))
            except Exception:
                counters[key] = 0
        limit, enabled = 3, True
        try:
            habit = habit_to_dict(get_or_create_habit(db, cid, parent_id))
            limit = int((habit.get("daily_limits") or {}).get(ctype, 3))
            enabled = ctype in (habit.get("enabled_types") or [ctype])
        except Exception:
            pass
        if not enabled:
            s["can_execute"] = False
            s["hint"] = "家长还没开启这个打卡类型"
        elif counters[key] >= limit:
            s["can_execute"] = False
            s["hint"] = f"今日这类打卡已满（{limit} 次），这件明天再记吧"
        counters[key] += 1


@router.post("/parse")
async def parse(
    req: AssistantParseRequest,
    request: Request,
    current_user=Depends(get_current_parent_user),
    db: Session = Depends(get_db),
):
    text = _normalize_text(req.text)
    if not text:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="说点什么吧")

    # 以令牌里的会话角色为准，忽略客户端上报的 role
    role = get_request_role(request)
    session_child_id = get_request_child_id(request)

    # 「不是阅读，是练琴」——先学会这个说法，再把它当成对上一句的纠正
    _learn_from_correction(text, current_user.id)

    last = memory.last(current_user.id)
    # 儿童会话锁定在进入时选定的孩子；家长有多娃时不点名也能接着说上一个孩子
    child_id = req.child_id
    if is_kid_role(role) and session_child_id is not None:
        child_id = session_child_id
    elif child_id is None and last and last.get("child_id"):
        child_id = last.get("child_id")
    ctx = _build_context(db, current_user, child_id, strict=False)
    current_child = ctx["current"]

    source = "rule"
    raws: list[dict] = []
    correction = None

    # 纠正上一句：直接给出「改后的那一条」，不再把整句拆成好几件事
    m_correct = _CORRECTION_RE.search(text)
    if m_correct and last and last.get("task_id"):
        right = m_correct.group(2).strip()
        target_task = None
        best_score = 1
        for t in ctx["tasks"]:
            s = _task_score(t.task_name, right)
            if s > best_score:
                best_score, target_task = s, t
        if target_task is None:
            for t in ctx["tasks"]:
                if _task_relevant(t.task_name, right):
                    target_task = t
                    break
        if target_task is not None:
            prev_name = ""
            for t in ctx["tasks"]:
                if t.id == last.get("task_id"):
                    prev_name = t.task_name or ""
                    break
            correction = {"from": prev_name, "to": target_task.task_name}
            raws = [
                {
                    "intent": "check_in",
                    "task_id": target_task.id,
                    "check_type": task_type_to_check_type(target_task.task_type)
                    or _guess_check_type(target_task.task_name or "")
                    or "homework",
                    "content": str(last.get("text") or text),
                    "say": f"好的，改成「{target_task.task_name}」对吗？",
                    "confidence": 0.95,
                }
            ]
            source = "memory"

    # 「再来一次 / 和刚才一样」：复用上一句，而不是让用户重说
    target_text = text
    repeated = False
    if not raws and any(p in text for p in REPEAT_PHRASES) and last and last.get("text"):
        target_text = str(last.get("text") or text)
        repeated = True

    # 已记住的别名要立刻生效：高置信度规则命中会跳过模型，所以必须先改写文本
    aliases = memory.alias_pairs(current_user.id)
    parse_text = apply_aliases(target_text, aliases)

    # 第一步：本地规则（支持一句话多件事），高置信度直接返回，零网络延迟
    if not raws:
        raws = _rule_parse_multi(parse_text, ctx, current_child.id)
    if not raws:
        single = _rule_parse(parse_text, ctx)
        if float(single.get("confidence") or 0) >= 0.6:
            raws = [single]

    # 第二步：规则识别不了才调用 AI；先查缓存
    if not raws:
        raw = None
        cached = _cache_get(current_user.id, parse_text)
        if cached:
            raw = cached
            source = "cache"
        else:
            try:
                context_text = _context_prompt(ctx)
                extra = _memory_prompt(current_user.id)
                if extra:
                    context_text = context_text + "\n\n" + extra
                model_text = await asyncio.wait_for(
                    _call_llm(context_text, parse_text), timeout=settings.AI_TIMEOUT_SECONDS
                )
                raw = _extract_json(model_text)
                if raw:
                    source = "ai"
                    _LLM_CACHE[(current_user.id, parse_text)] = (time.time(), raw)
            except Exception as exc:  # 网络/额度/格式问题都不该让用户看到 500
                logger.warning("assistant llm failed: %s", exc)
        if raw:
            raws = [raw]

    # 第三步：仍然失败就退回规则结果（unknown），保证一定有响应
    if not raws:
        raws = [_rule_parse(parse_text, ctx)]
        source = "rule"

    steps = [_normalize(r, ctx, parse_text, db, current_user.id) for r in raws]
    steps = [s for s in steps if s.get("action") or s.get("intent") == "unknown"] or steps
    if is_kid_role(role):
        steps = [refuse_kid_score_adjust(s) if is_score_adjust_step(s) else s for s in steps]
    for s in steps:
        fallback = s.get("say") or "要记下这件事吗？"
        s["say"] = _confirm_say(s.get("say") or "", fallback)
    _apply_daily_limits(steps, db, current_user.id)
    first = steps[0]

    data = dict(first)
    data["source"] = source
    data["text"] = target_text
    data["repeated"] = repeated

    real_actions = []
    for s in steps:
        if not s.get("action"):
            continue
        a = dict(s["action"])
        a["can_execute"] = bool(s.get("can_execute"))
        real_actions.append(a)
    data["actions"] = real_actions
    data["steps"] = [
        {
            "title": s.get("title", ""),
            "subtitle": s.get("subtitle", ""),
            "score_text": s.get("score_text", ""),
            "can_execute": s.get("can_execute", False),
            "hint": s.get("hint", ""),
        }
        for s in steps
    ]

    if len(real_actions) > 1:
        ok = all(s.get("can_execute") for s in steps)
        data["intent"] = "multi"
        data["title"] = f"我理解成 {len(real_actions)} 件事"
        data["subtitle"] = "；".join(
            f"{s.get('subtitle')} {s.get('score_text')}".strip() for s in data["steps"] if s.get("subtitle")
        )
        data["score_text"] = ""
        data["can_execute"] = ok
        blocking = next(
            (s.get("hint") for s in steps if not s.get("can_execute") and s.get("hint")),
            "",
        )
        data["hint"] = blocking or ("" if ok else "有一步暂时做不了，看看提示")
        data["say"] = (
            f"要一起记下这 {len(real_actions)} 件事吗？"
            if ok
            else f"这 {len(real_actions)} 件事里有一件做不了，先看看提示"
        )
        data["action"] = real_actions[0]

    if correction:
        data["correction"] = correction
        data["intent"] = "check_in"
        data["say"] = f"好的，从「{correction['from']}」改成「{correction['to']}」，对吗？"

    # 记住这一轮，供「再来一次」和下次上下文使用
    first_task_id = next(
        (a.get("task_id") for a in real_actions if a.get("type") == "check_in" and a.get("task_id")),
        None,
    )
    memory.remember(
        current_user.id,
        target_text,
        str(data.get("intent") or "unknown"),
        (data.get("child") or {}).get("id"),
        summary=str(data.get("subtitle") or data.get("title") or ""),
        source=source,
        task_id=first_task_id,
    )

    tip = _memory_tip(last, ctx["children"])
    data["memory"] = {
        "tip": tip,
        "has_history": bool(tip),
        "aliases": memory.alias_pairs(current_user.id),
    }
    return data


@router.post("/remember")
def remember_result(
    req: AssistantRememberRequest,
    current_user=Depends(get_current_parent_user),
):
    """前端执行完把结果回写，便于下次说「再来一次」。"""
    memory.mark_applied(current_user.id, req.summary)
    return {"ok": True}


@router.post("/learn")
def learn_alias(
    req: AssistantLearnRequest,
    current_user=Depends(get_current_parent_user),
):
    """用户纠正「这句话应该是练琴」，记住这个映射。"""
    memory.learn_alias(current_user.id, req.phrase, req.target)
    return {"ok": True, "phrase": req.phrase, "target": req.target}


@router.get("/suggestions")
def suggestions(
    request: Request,
    child_id: Optional[int] = None,
    role: str = "parent",
    current_user=Depends(get_current_parent_user),
    db: Session = Depends(get_db),
):
    session_role_name = get_request_role(request)
    session_child_id = get_request_child_id(request)
    if is_kid_role(session_role_name) and session_child_id is not None:
        child_id = session_child_id
    # 会话角色优先于客户端 query，避免儿童端被提示「加 5 颗星」
    role = session_role_name if session_role_name else role
    ctx = _build_context(db, current_user, child_id)
    child = ctx["current"]
    items = []

    for t in ctx["tasks"][:3]:
        items.append(
            {
                "icon": "check",
                "text": f"我{t.task_name}啦",
                "hint": t.task_name,
            }
        )

    if role == "kid":
        items.append({"icon": "reward", "text": "我还有多少星星呀", "hint": "查积分"})
        items.append({"icon": "tomato", "text": "我要专注 25 分钟", "hint": "番茄钟"})
    else:
        items.append({"icon": "star", "text": f"给{child.name}加 5 颗星", "hint": "调整星星"})
        items.append({"icon": "query", "text": "今天表现怎么样", "hint": "今日汇总"})

    return {
        "child": {"id": child.id, "name": child.name},
        "items": items[:4],
        "tip": _memory_tip(memory.last(current_user.id), ctx["children"]),
        "last": (memory.last(current_user.id) or {}).get("text", ""),
    }
