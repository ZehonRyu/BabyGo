<template>
  <div class="layout-container">
    <aside class="layout-sidebar">
      <div class="sidebar-logo">
        <h2>小成长星</h2>
        <p>管理后台</p>
      </div>
      <nav class="sidebar-nav">
        <router-link v-for="item in menuItems" :key="item.path" :to="item.path" 
                     :class="['nav-item', { active: $route.path === item.path }]">
          <el-icon :size="20"><component :is="item.icon" /></el-icon>
          <span>{{ item.label }}</span>
        </router-link>
      </nav>
    </aside>
    <main class="layout-main">
      <header class="layout-header">
        <div class="header-left">
          <h1>{{ currentTitle }}</h1>
        </div>
        <div class="header-right">
          <el-dropdown>
            <span class="user-info">
              <el-icon><User /></el-icon>
              {{ store.user?.nickname || '管理员' }}
              <el-icon><ArrowDown /></el-icon>
            </span>
            <template #dropdown>
              <el-dropdown-menu>
                <el-dropdown-item @click="handleLogout">退出登录</el-dropdown-item>
              </el-dropdown-menu>
            </template>
          </el-dropdown>
        </div>
      </header>
      <div class="layout-content">
        <router-view />
      </div>
    </main>
  </div>
</template>

<script setup lang="ts">
import { computed } from 'vue'
import { useStore } from '@/store'
import { useRouter } from 'vue-router'
import {
  DataBoard,
  User,
  Avatar,
  List,
  Timer,
  Present,
  Document,
  CircleCheck,
  Setting,
  View,
  ArrowDown
} from '@element-plus/icons-vue'
import { ElMessage } from 'element-plus'

const store = useStore()
const router = useRouter()

const menuItems = [
  { path: '/dashboard', label: '数据概览', icon: DataBoard },
  { path: '/user', label: '用户管理', icon: User },
  { path: '/child', label: '儿童档案', icon: Avatar },
  { path: '/task', label: '任务配置', icon: List },
  { path: '/check', label: '打卡记录', icon: CircleCheck },
  { path: '/content-review', label: '内容巡检', icon: View },
  { path: '/tomato', label: '番茄专注', icon: Timer },
  { path: '/reward', label: '积分奖励', icon: Present },
  { path: '/promise', label: '亲子承诺', icon: Document },
  { path: '/settings', label: '系统配置', icon: Setting }
]

const titleMap: Record<string, string> = {
  '/dashboard': '数据概览',
  '/user': '用户管理',
  '/child': '儿童档案',
  '/task': '任务配置',
  '/check': '打卡记录',
  '/content-review': '内容巡检',
  '/tomato': '番茄专注',
  '/reward': '积分奖励',
  '/promise': '亲子承诺',
  '/settings': '系统配置'
}

const currentTitle = computed(() => titleMap[router.currentRoute.value.path] || '')

const handleLogout = () => {
  store.logout()
  router.push('/login')
  ElMessage.success('已退出登录')
}
</script>

<style scoped>
.layout-container {
  display: flex;
  height: 100vh;
  overflow: hidden;
}

.layout-sidebar {
  width: 220px;
  background: linear-gradient(180deg, var(--brand-primary) 0%, var(--brand-primary-dark) 100%);
  color: #fff;
  display: flex;
  flex-direction: column;
}

.sidebar-logo {
  padding: 24px;
  text-align: center;
  border-bottom: 1px solid rgba(255, 255, 255, 0.1);
}

.sidebar-logo h2 {
  margin: 0;
  font-size: 18px;
  font-weight: 600;
}

.sidebar-logo p {
  margin: 4px 0 0;
  font-size: 12px;
  opacity: 0.8;
}

.sidebar-nav {
  flex: 1;
  padding: 16px 0;
}

.nav-item {
  display: flex;
  align-items: center;
  padding: 12px 24px;
  color: rgba(255, 255, 255, 0.9);
  text-decoration: none;
  transition: all 0.3s;
}

.nav-item:hover {
  background: rgba(255, 255, 255, 0.1);
}

.nav-item.active {
  background: rgba(255, 255, 255, 0.2);
  color: #fff;
}

.nav-item span {
  margin-left: 12px;
  font-size: 14px;
}

.layout-main {
  flex: 1;
  display: flex;
  flex-direction: column;
  background: #f5f7fa;
}

.layout-header {
  background: #fff;
  padding: 0 24px;
  height: 60px;
  display: flex;
  align-items: center;
  justify-content: space-between;
  border-bottom: 1px solid #e8e8e8;
}

.header-left h1 {
  margin: 0;
  font-size: 18px;
  font-weight: 600;
  color: #333;
}

.user-info {
  display: flex;
  align-items: center;
  cursor: pointer;
  padding: 8px 12px;
  border-radius: 4px;
  transition: background 0.3s;
}

.user-info:hover {
  background: #f5f7fa;
}

.user-info .el-icon {
  margin: 0 8px;
}

.layout-content {
  flex: 1;
  padding: 24px;
  overflow-y: auto;
}
</style>
