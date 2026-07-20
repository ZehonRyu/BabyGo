<template>
  <div class="page-container">
    <div class="page-header"><h2>任务配置</h2></div>
    <el-card>
      <el-table :data="rows" border stripe v-loading="loading">
        <el-table-column prop="id" label="ID" width="80" />
        <el-table-column prop="task_name" label="任务名" min-width="140" />
        <el-table-column prop="task_type" label="类型" width="100" />
        <el-table-column prop="cycle_type" label="周期" width="100" />
        <el-table-column prop="reward_score" label="奖励" width="90" />
        <el-table-column prop="penalty_score" label="惩罚" width="90" />
        <el-table-column prop="parent_id" label="家长ID" width="90" />
        <el-table-column prop="child_id" label="儿童ID" width="90" />
        <el-table-column prop="is_active" label="启用" width="90">
          <template #default="scope">
            <el-tag :type="scope.row.is_active ? 'success' : 'info'">{{ scope.row.is_active ? '是' : '否' }}</el-tag>
          </template>
        </el-table-column>
      </el-table>
      <el-pagination class="pagination" layout="total, prev, pager, next" :total="total" v-model:current-page="page" :page-size="pageSize" @current-change="load" />
    </el-card>
  </div>
</template>

<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { adminApi } from '@/api'
const rows = ref<any[]>([])
const total = ref(0)
const page = ref(1)
const pageSize = 20
const loading = ref(false)
const load = async () => {
  loading.value = true
  try {
    const res: any = await adminApi.listTasks({ page: page.value, page_size: pageSize })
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
