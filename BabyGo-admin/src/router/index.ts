import { createRouter, createWebHistory } from 'vue-router'
import type { RouteRecordRaw } from 'vue-router'

const routes: RouteRecordRaw[] = [
  {
    path: '/login',
    name: 'Login',
    component: () => import('@/views/Login.vue')
  },
  {
    path: '/',
    name: 'Layout',
    component: () => import('@/layout/Layout.vue'),
    redirect: '/dashboard',
    children: [
      {
        path: '/dashboard',
        name: 'Dashboard',
        component: () => import('@/views/Dashboard.vue')
      },
      {
        path: '/user',
        name: 'User',
        component: () => import('@/views/User.vue')
      },
      {
        path: '/child',
        name: 'Child',
        component: () => import('@/views/Child.vue')
      },
      {
        path: '/task',
        name: 'Task',
        component: () => import('@/views/Task.vue')
      },
      {
        path: '/tomato',
        name: 'Tomato',
        component: () => import('@/views/Tomato.vue')
      },
      {
        path: '/reward',
        name: 'Reward',
        component: () => import('@/views/Reward.vue')
      },
      {
        path: '/promise',
        name: 'Promise',
        component: () => import('@/views/Promise.vue')
      },
      {
        path: '/check',
        name: 'Check',
        component: () => import('@/views/Check.vue')
      },
      {
        path: '/content-review',
        name: 'ContentReview',
        component: () => import('@/views/ContentReview.vue')
      },
      {
        path: '/settings',
        name: 'Settings',
        component: () => import('@/views/Settings.vue')
      }
    ]
  }
]

const router = createRouter({
  history: createWebHistory(),
  routes
})

router.beforeEach((to, _from, next) => {
  const token = localStorage.getItem('token')
  if (to.path !== '/login' && !token) {
    next('/login')
  } else {
    next()
  }
})

export default router
