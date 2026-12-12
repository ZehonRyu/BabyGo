from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.orm import Session
from app.schemas.reward import RewardConfigCreate, RewardConfigUpdate, RewardConfigResponse, RewardExchangeCreate, RewardExchangeUpdate, RewardExchangeResponse, ScoreFlowResponse
from app.models.reward import RewardExchange
from app.crud.reward import create_reward_config, get_reward_configs_by_parent, get_reward_config_by_id, update_reward_config, delete_reward_config, create_reward_exchange, get_reward_exchanges_by_parent, update_reward_exchange, get_score_flows_by_child, update_child_score, create_score_flow
from app.crud.child import get_child_by_id
from app.db.session import get_db
from app.middleware.auth import get_current_parent_user, require_parent_session

router = APIRouter(prefix="/api/reward", tags=["reward"])


def _exchange_dict(exchange, reward, child) -> dict:
    """兑换申请统一出参：带上申请人（孩子）信息，家长端才能看出是谁申请的。"""
    return {
        "id": exchange.id,
        "child_id": exchange.child_id,
        "child_name": getattr(child, "name", "") or "",
        "child_avatar": getattr(child, "avatar_url", None),
        "reward_id": exchange.reward_id,
        "reward_name": reward.reward_name if reward else "",
        "required_score": float(reward.required_score) if reward else 0,
        "status": exchange.status,
        "apply_time": exchange.apply_time,
        "approve_time": exchange.approve_time,
        "remark": exchange.remark,
    }

@router.post("/config", response_model=RewardConfigResponse)
def create_reward(reward: RewardConfigCreate, current_user = Depends(require_parent_session), 
                  db: Session = Depends(get_db)):
    return create_reward_config(db, current_user.id, reward)

@router.get("/config", response_model=list[RewardConfigResponse])
def list_rewards(current_user = Depends(get_current_parent_user), db: Session = Depends(get_db)):
    return get_reward_configs_by_parent(db, current_user.id)

@router.put("/config/{reward_id}", response_model=RewardConfigResponse)
def update_reward(reward_id: int, reward: RewardConfigUpdate, current_user = Depends(require_parent_session), 
                  db: Session = Depends(get_db)):
    updated_reward = update_reward_config(db, reward_id, current_user.id, reward)
    if not updated_reward:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="奖励配置不存在")
    return updated_reward

@router.delete("/config/{reward_id}", response_model=dict)
def delete_reward(reward_id: int, current_user = Depends(require_parent_session), 
                  db: Session = Depends(get_db)):
    success = delete_reward_config(db, reward_id, current_user.id)
    if not success:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="奖励配置不存在")
    return {"message": "删除成功"}

@router.post("/exchange", response_model=RewardExchangeResponse)
def apply_exchange(exchange: RewardExchangeCreate, current_user = Depends(get_current_parent_user), 
                   db: Session = Depends(get_db)):
    child = get_child_by_id(db, exchange.child_id)
    if not child or child.parent_id != current_user.id:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="儿童不存在")
    
    reward = get_reward_config_by_id(db, exchange.reward_id)
    if not reward or reward.parent_id != current_user.id:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="奖励配置不存在")
    
    if child.available_score < reward.required_score:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="积分不足")
    
    db_exchange = create_reward_exchange(db, exchange)
    
    return _exchange_dict(db_exchange, reward, child)

@router.get("/exchange/list", response_model=list[RewardExchangeResponse])
def list_exchanges(status: int = None, current_user = Depends(get_current_parent_user), 
                   db: Session = Depends(get_db)):
    exchanges = get_reward_exchanges_by_parent(db, current_user.id, status)
    result = []
    child_cache = {}
    for exchange in exchanges:
        reward = get_reward_config_by_id(db, exchange.reward_id)
        if exchange.child_id not in child_cache:
            child_cache[exchange.child_id] = get_child_by_id(db, exchange.child_id)
        result.append(_exchange_dict(exchange, reward, child_cache[exchange.child_id]))
    return result

@router.put("/exchange/{exchange_id}", response_model=RewardExchangeResponse)
def approve_exchange(exchange_id: int, update_data: RewardExchangeUpdate, 
                     current_user = Depends(require_parent_session), db: Session = Depends(get_db)):
    exchange = db.query(RewardExchange).filter_by(id=exchange_id).first()
    if not exchange:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="兑换申请不存在")
    
    child = get_child_by_id(db, exchange.child_id)
    if not child or child.parent_id != current_user.id:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="无权操作")
    
    reward = get_reward_config_by_id(db, exchange.reward_id)

    # 幂等保护：已同意/已驳回的申请不能再处理一次，否则会重复扣星。
    if exchange.status != 1:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="该申请已处理过了" if exchange.status == 2 else "该申请已被驳回",
        )

    # 在更新积分之前先记录原始积分
    balance_before = float(child.available_score)

    updated_exchange = update_reward_exchange(db, exchange_id, update_data)

    if update_data.status == 2:
        score_change = -float(reward.required_score)
        update_child_score(db, exchange.child_id, score_change)
        create_score_flow(db, exchange.child_id, balance_before, score_change,
                          "exchange", "reward", exchange_id, f"兑换奖励扣减积分")
    
    return _exchange_dict(updated_exchange, reward, child)

@router.get("/score/flow", response_model=list[ScoreFlowResponse])
def list_score_flows(child_id: int, page: int = 1, page_size: int = 20, 
                     current_user = Depends(get_current_parent_user), db: Session = Depends(get_db)):
    child = get_child_by_id(db, child_id)
    if not child or child.parent_id != current_user.id:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="儿童不存在")
    return get_score_flows_by_child(db, child_id, page, page_size)
