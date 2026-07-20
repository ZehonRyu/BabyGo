<template>
  <div class="page-container">
    <div class="page-header"><h2>亲子承诺</h2></div>
    <el-card>
      <el-table :data="rows" border stripe v-loading="loading">
        <el-table-column prop="id" label="ID" width="80" />
        <el-table-column prop="title" label="标题" min-width="140" />
        <el-table-column prop="content" label="内容" min-width="200" show-overflow-tooltip />
        <el-table-column prop="parent_id" label="家长ID" width="90" />
        <el-table-column prop="child_id" label="儿童ID" width="90" />
        <el-table-column prop="status" label="状态" width="90" />
        <el-table-column prop="created_at" label="创建时间" width="180">
          <template #default="scope">{{ formatDate(scope.row.created_at) }}</template>
        </el-table-column>
      </el-table>
      <el-pagination class="pagination" layout="total, prev, pager, next" :total="total" v-model:current-page="page" :page-size="pageSize" @current-change="load" />
    </el-card>
  </div>
</template>

<script setup lang="ts">
import { onMounted, ref } from 'vue'
import dayjs from 'dayjs'
import { adminApi } from '@/api'
const rows = ref<any[]>([])
const total = ref(0)
const page = ref(1)
const pageSize = 20
const loading = ref(false)
const formatDate = (d: string) => d ? dayjs(d).format('YYYY-MM-DD HH:mm:ss') : '-'
const load = async () => {
  loading.value = true
  try {
    const res: any = await adminApi.listPromises({ page: page.value, page_size: pageSize })
    rows.value = res.items || []
    total.value = res.total || 0
  } finally { loading.value = false }
}
onMounted(load)
</script>

<style scoped>
.page-header { margin-bottom: 20px; }
.page-header h2 { margin: 0; font-size: 20px; }
.pagination { margin-top: 20px; justify-content: flex-end; }
</style>
