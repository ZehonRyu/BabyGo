from sqlalchemy.orm import Session
from app.models.reward import RewardConfig, RewardExchange, ScoreFlow
from app.schemas.reward import RewardConfigCreate, RewardConfigUpdate, RewardExchangeCreate, RewardExchangeUpdate
from datetime import datetime

def get_reward_config_by_id(db: Session, reward_id: int) -> RewardConfig:
    return db.query(RewardConfig).filter(RewardConfig.id == reward_id).first()

def get_reward_configs_by_parent(db: Session, parent_id: int) -> list:
    return db.query(RewardConfig).filter(RewardConfig.parent_id == parent_id, RewardConfig.is_active == True).all()

def create_reward_config(db: Session, parent_id: int, reward: RewardConfigCreate) -> RewardConfig:
    db_reward = RewardConfig(
        parent_id=parent_id,
        reward_name=reward.reward_name,
        required_score=reward.required_score,
        description=reward.description
    )
    db.add(db_reward)
    db.commit()
    db.refresh(db_reward)
    return db_reward

def update_reward_config(db: Session, reward_id: int, parent_id: int, reward: RewardConfigUpdate) -> RewardConfig:
    db_reward = get_reward_config_by_id(db, reward_id)
    if db_reward and db_reward.parent_id == parent_id:
        if reward.reward_name:
            db_reward.reward_name = reward.reward_name
        if reward.required_score is not None:
            db_reward.required_score = reward.required_score
        if reward.description is not None:
            db_reward.description = reward.description
        if reward.is_active is not None:
            db_reward.is_active = reward.is_active
        db.commit()
        db.refresh(db_reward)
    return db_reward

def delete_reward_config(db: Session, reward_id: int, parent_id: int) -> bool:
    db_reward = get_reward_config_by_id(db, reward_id)
    if db_reward and db_reward.parent_id == parent_id:
        db_reward.is_active = False
        db.commit()
        return True
    return False

def create_reward_exchange(db: Session, exchange: RewardExchangeCreate) -> RewardExchange:
    db_exchange = RewardExchange(
        child_id=exchange.child_id,
        reward_id=exchange.reward_id,
        status=1,
        apply_time=datetime.now()
    )
    db.add(db_exchange)
    db.commit()
    db.refresh(db_exchange)
    return db_exchange

def get_reward_exchanges_by_parent(db: Session, parent_id: int, status: int = None) -> list:
    query = db.query(RewardExchange).join(RewardExchange.child).filter(
        RewardExchange.child.has(parent_id=parent_id)
    )
    if status is not None:
        query = query.filter(RewardExchange.status == status)
    return query.order_by(RewardExchange.apply_time.desc()).all()

def update_reward_exchange(db: Session, exchange_id: int, update_data: RewardExchangeUpdate) -> RewardExchange:
    db_exchange = db.query(RewardExchange).filter(RewardExchange.id == exchange_id).first()
    if db_exchange:
        db_exchange.status = update_data.status
        db_exchange.approve_time = datetime.now()
        if update_data.remark:
            db_exchange.remark = update_data.remark
        db.commit()
        db.refresh(db_exchange)
    return db_exchange

def create_score_flow(db: Session, child_id: int, balance_before: float, change_amount: float, 
                      change_type: str, related_type: str = None, related_id: int = None, 
                      description: str = None) -> ScoreFlow:
    # 库里的 Numeric 列读出来是 Decimal，跟 float 相加会直接 TypeError，统一先归一化
    balance_before = float(balance_before or 0)
    change_amount = float(change_amount or 0)
    balance_after = balance_before + change_amount
    db_flow = ScoreFlow(
        child_id=child_id,
        change_type=change_type,
        change_amount=change_amount,
        balance_before=balance_before,
        balance_after=balance_after,
        related_type=related_type,
        related_id=related_id,
        description=description
    )
    db.add(db_flow)
    db.commit()
    db.refresh(db_flow)
    return db_flow

def get_score_flows_by_child(db: Session, child_id: int, page: int = 1, page_size: int = 20) -> list:
    offset = (page - 1) * page_size
    return db.query(ScoreFlow).filter(ScoreFlow.child_id == child_id).order_by(
        ScoreFlow.created_at.desc()
    ).offset(offset).limit(page_size).all()

def update_child_score(db: Session, child_id: int, score_change: float) -> bool:
    from app.models.child import ChildInfo
    child = db.query(ChildInfo).filter(ChildInfo.id == child_id).first()
    if child:
        # 调用方可能传进 Decimal（Numeric 列）或 None，这里统一成 float，
        # 否则 float + Decimal 会抛 TypeError，整个审核/结算事务回滚
        delta = float(score_change or 0)
        child.available_score = max(0.0, float(child.available_score or 0) + delta)
        if delta > 0:
            child.total_score = float(child.total_score or 0) + delta
        db.commit()
        db.refresh(child)
        return True
    return False
