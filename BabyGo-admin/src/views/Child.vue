<template>
  <div class="page-container">
    <div class="page-header">
      <h2>儿童档案</h2>
    </div>
    <el-card>
      <el-table :data="children" border stripe v-loading="loading">
        <el-table-column prop="id" label="ID" width="80" />
        <el-table-column prop="name" label="姓名" width="100" />
        <el-table-column prop="age" label="年龄" width="80" />
        <el-table-column prop="parent_name" label="家长" width="120" />
        <el-table-column prop="parent_phone" label="家长手机" width="140" />
        <el-table-column prop="available_score" label="可用积分" width="120" />
        <el-table-column prop="total_score" label="累计积分" width="120" />
        <el-table-column prop="status" label="状态" width="100">
          <template #default="scope">
            <el-tag :type="scope.row.status ? 'success' : 'warning'">
              {{ scope.row.status ? '正常' : '禁用' }}
            </el-tag>
          </template>
        </el-table-column>
        <el-table-column prop="created_at" label="创建时间" width="180">
          <template #default="scope">{{ formatDate(scope.row.created_at) }}</template>
        </el-table-column>
      </el-table>
      <el-pagination
        class="pagination"
        layout="total, prev, pager, next"
        :total="total"
        v-model:current-page="page"
        :page-size="pageSize"
        @current-change="load"
      />
    </el-card>
  </div>
</template>

<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { adminApi } from '@/api'
import dayjs from 'dayjs'

const children = ref<any[]>([])
const total = ref(0)
const page = ref(1)
const pageSize = 20
const loading = ref(false)
const formatDate = (date: string) => dayjs(date).format('YYYY-MM-DD HH:mm:ss')

const load = async () => {
  loading.value = true
  try {
    const res: any = await adminApi.listChildren({ page: page.value, page_size: pageSize })
    children.value = res.items || []
    total.value = res.total || 0
  } finally {
    loading.value = false
  }
}

onMounted(load)
</script>

<style scoped>
.page-header { margin-bottom: 20px; }
.page-header h2 { margin: 0; font-size: 20px; }
.pagination { margin-top: 20px; justify-content: flex-end; }
</style>
