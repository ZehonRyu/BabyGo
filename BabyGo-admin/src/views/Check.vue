<template>
  <div class="page-container">
    <div class="page-header"><h2>打卡记录</h2></div>
    <el-card>
      <el-table :data="rows" border stripe v-loading="loading">
        <el-table-column prop="id" label="ID" width="80" />
        <el-table-column prop="child_id" label="儿童ID" width="90" />
        <el-table-column prop="check_type" label="类型" width="120" />
        <el-table-column prop="content" label="内容" min-width="160" />
        <el-table-column prop="score_change" label="积分" width="90" />
        <el-table-column prop="pending_score" label="待审分" width="90" />
        <el-table-column prop="review_status" label="审核" width="90">
          <template #default="scope">
            {{ ({0:'自动',1:'待审',2:'通过',3:'拒绝'} as any)[scope.row.review_status] ?? scope.row.review_status }}
          </template>
        </el-table-column>
        <el-table-column prop="check_time" label="时间" width="180">
          <template #default="scope">{{ formatDate(scope.row.check_time) }}</template>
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
    const res: any = await adminApi.listChecks({ page: page.value, page_size: pageSize })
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
