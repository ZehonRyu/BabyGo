import request from './request'

export const userApi = {
  login(data: { phone: string; password: string; code: string }) {
    return request.post('/user/login', data)
  },
  register(data: { phone: string; password: string; nickname?: string; code: string }) {
    return request.post('/user/register', data)
  },
  sendSmsCode(data: { phone: string; purpose?: string }) {
    return request.post('/user/sms-code', data)
  },
  getMe() {
    return request.get('/user/me')
  },
  updateMe(data: { nickname?: string; avatar_url?: string }) {
    return request.put('/user/me', data)
  }
}

export const adminApi = {
  dashboard() {
    return request.get('/admin/dashboard')
  },
  listUsers(params?: { page?: number; page_size?: number; keyword?: string }) {
    return request.get('/admin/users', { params })
  },
  updateUserStatus(id: number, enabled: boolean) {
    return request.put(`/admin/users/${id}/status`, null, { params: { enabled } })
  },
  listChildren(params?: { page?: number; page_size?: number }) {
    return request.get('/admin/children', { params })
  },
  listTasks(params?: { page?: number; page_size?: number }) {
    return request.get('/admin/tasks', { params })
  },
  listChecks(params?: { page?: number; page_size?: number }) {
    return request.get('/admin/checks', { params })
  },
  listTomatoes(params?: { page?: number; page_size?: number }) {
    return request.get('/admin/tomatoes', { params })
  },
  listRewards(params?: { page?: number; page_size?: number }) {
    return request.get('/admin/rewards', { params })
  },
  listPromises(params?: { page?: number; page_size?: number }) {
    return request.get('/admin/promises', { params })
  },
  contentReview(params?: { page?: number; page_size?: number }) {
    return request.get('/admin/content-review', { params })
  },
  deleteCheck(id: number) {
    return request.delete(`/admin/checks/${id}`)
  },
  deletePromise(id: number) {
    return request.delete(`/admin/promises/${id}`)
  },
  getSystemConfig() {
    return request.get('/admin/system-config')
  },
  updateSystemConfig(data: { items: { key: string; value: string; description?: string }[] }) {
    return request.put('/admin/system-config', data)
  }
}

export const childApi = {
  create(data: { name: string; age?: number; avatar_url?: string }) {
    return request.post('/child', data)
  },
  list() {
    return request.get('/child')
  },
  get(id: number) {
    return request.get(`/child/${id}`)
  },
  update(id: number, data: { name?: string; age?: number; avatar_url?: string }) {
    return request.put(`/child/${id}`, data)
  },
  delete(id: number) {
    return request.delete(`/child/${id}`)
  }
}

export const taskApi = {
  create(data: { child_id?: number; task_name: string; task_type: string; cycle_type?: string; reward_score?: number; penalty_score?: number; description?: string }) {
    return request.post('/task', data)
  },
  list(child_id?: number) {
    return request.get('/task', { params: { child_id } })
  },
  get(id: number) {
    return request.get(`/task/${id}`)
  },
  update(id: number, data: { task_name?: string; task_type?: string; cycle_type?: string; reward_score?: number; penalty_score?: number; description?: string; is_active?: boolean }) {
    return request.put(`/task/${id}`, data)
  },
  delete(id: number) {
    return request.delete(`/task/${id}`)
  },
  createCheck(data: { child_id: number; task_id?: number; check_type: string; content?: string; image_urls?: string[] }) {
    return request.post('/task/check', data)
  },
  listCheck(child_id: number, page?: number, page_size?: number) {
    return request.get('/task/check/list', { params: { child_id, page, page_size } })
  }
}

export const tomatoApi = {
  create(data: { child_id: number; task_id?: number; plan_duration_minutes: number; device_type: string }) {
    return request.post('/tomato', data)
  },
  getStatus(child_id: number) {
    return request.get('/tomato/status', { params: { child_id } })
  },
  get(id: number) {
    return request.get(`/tomato/${id}`)
  },
  stop(id: number, status?: number) {
    return request.put(`/tomato/${id}/stop`, {}, { params: { status } })
  },
  remoteStop(data: { tomato_id: number }) {
    return request.post('/tomato/remote/stop', data)
  },
  list(child_id: number, page?: number, page_size?: number) {
    return request.get('/tomato/list', { params: { child_id, page, page_size } })
  }
}

export const rewardApi = {
  createConfig(data: { reward_name: string; required_score: number; description?: string }) {
    return request.post('/reward/config', data)
  },
  listConfig() {
    return request.get('/reward/config')
  },
  updateConfig(id: number, data: { reward_name?: string; required_score?: number; description?: string; is_active?: boolean }) {
    return request.put(`/reward/config/${id}`, data)
  },
  deleteConfig(id: number) {
    return request.delete(`/reward/config/${id}`)
  },
  createExchange(data: { child_id: number; reward_id: number }) {
    return request.post('/reward/exchange', data)
  },
  listExchange(status?: number) {
    return request.get('/reward/exchange/list', { params: { status } })
  },
  approveExchange(id: number, data: { status: number; remark?: string }) {
    return request.put(`/reward/exchange/${id}`, data)
  },
  listScoreFlow(child_id: number, page?: number, page_size?: number) {
    return request.get('/reward/score/flow', { params: { child_id, page, page_size } })
  }
}

export const promiseApi = {
  create(data: { child_id: number; title: string; content: string; reward_rule?: string; penalty_rule?: string; signature_image?: string; start_date?: string; end_date?: string }) {
    return request.post('/promise', data)
  },
  list(child_id?: number) {
    return request.get('/promise', { params: { child_id } })
  },
  get(id: number) {
    return request.get(`/promise/${id}`)
  },
  update(id: number, data: { title?: string; content?: string; reward_rule?: string; penalty_rule?: string; signature_image?: string; status?: number }) {
    return request.put(`/promise/${id}`, data)
  },
  delete(id: number) {
    return request.delete(`/promise/${id}`)
  }
}
