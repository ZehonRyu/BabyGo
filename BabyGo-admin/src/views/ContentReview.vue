<template>
  <div class="page-container">
    <div class="page-header"><h2>内容巡检</h2></div>
    <el-row :gutter="16">
      <el-col :span="14">
        <el-card>
          <template #header>近期打卡备注</template>
          <el-table :data="checks" border stripe v-loading="loading">
            <el-table-column prop="id" label="ID" width="70" />
            <el-table-column prop="child_id" label="儿童" width="80" />
            <el-table-column prop="check_type" label="类型" width="100" />
            <el-table-column prop="content" label="内容" min-width="180" />
            <el-table-column prop="review_status" label="审核" width="80">
              <template #default="scope">{{ reviewLabel(scope.row.review_status) }}</template>
            </el-table-column>
            <el-table-column label="操作" width="90">
              <template #default="scope">
                <el-button type="danger" link @click="removeCheck(scope.row.id)">删除</el-button>
              </template>
            </el-table-column>
          </el-table>
        </el-card>
      </el-col>
      <el-col :span="10">
        <el-card>
          <template #header>承诺书摘要</template>
          <el-table :data="promises" border stripe v-loading="loading">
            <el-table-column prop="id" label="ID" width="70" />
            <el-table-column prop="title" label="标题" min-width="100" />
            <el-table-column prop="content" label="内容" min-width="120" show-overflow-tooltip />
            <el-table-column label="孩子确认" width="90">
              <template #default="scope">{{ scope.row.kid_accepted ? '是' : '否' }}</template>
            </el-table-column>
            <el-table-column label="操作" width="90">
              <template #default="scope">
                <el-button type="danger" link @click="removePromise(scope.row.id)">删除</el-button>
              </template>
            </el-table-column>
          </el-table>
        </el-card>
      </el-col>
    </el-row>
  </div>
</template>

<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { ElMessage, ElMessageBox } from 'element-plus'
import { adminApi } from '@/api'

const checks = ref<any[]>([])
const promises = ref<any[]>([])
const loading = ref(false)

const reviewLabel = (s: number) => {
  const map: Record<number, string> = { 0: '自动', 1: '待审', 2: '通过', 3: '拒绝' }
  return map[s] ?? String(s)
}

const load = async () => {
  loading.value = true
  try {
    const res: any = await adminApi.contentReview({ page: 1, page_size: 30 })
    checks.value = res.checks || []
    promises.value = res.promises || []
  } finally {
    loading.value = false
  }
}

const removeCheck = async (id: number) => {
  await ElMessageBox.confirm('确认删除该打卡记录？', '提示')
  await adminApi.deleteCheck(id)
  ElMessage.success('已删除')
  load()
}

const removePromise = async (id: number) => {
  await ElMessageBox.confirm('确认删除该承诺书？', '提示')
  await adminApi.deletePromise(id)
  ElMessage.success('已删除')
  load()
}

onMounted(load)
</script>

<style scoped>
.page-header { margin-bottom: 20px; }
.page-header h2 { margin: 0; font-size: 20px; }
</style>
