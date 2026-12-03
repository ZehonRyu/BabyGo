<template>
  <div class="page-container">
    <div class="page-header">
      <h2>系统配置</h2>
      <el-button type="primary" :loading="saving" @click="save">保存配置</el-button>
    </div>
    <el-card v-loading="loading">
      <el-alert
        title="这里配置会影响全平台默认规则：新家长奖励模板、儿童数量上限、维护公告等。"
        type="info"
        :closable="false"
        style="margin-bottom: 16px"
      />
      <el-form label-width="180px">
        <el-form-item v-for="item in formItems" :key="item.key" :label="item.label">
          <el-input
            v-if="item.type === 'text' || item.type === 'json'"
            v-model="item.value"
            :type="item.type === 'json' ? 'textarea' : 'text'"
            :rows="item.type === 'json' ? 4 : 1"
          />
          <el-switch v-else-if="item.type === 'bool'" v-model="item.boolValue" />
          <el-input-number v-else-if="item.type === 'number'" v-model="item.numberValue" :min="1" :max="20" />
          <div class="desc">{{ item.description }}</div>
        </el-form-item>
      </el-form>
    </el-card>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { adminApi } from '@/api'
import { ElMessage } from 'element-plus'

const loading = ref(false)
const saving = ref(false)
const raw = ref<any[]>([])

const labels: Record<string, { label: string; type: string }> = {
  default_check_rewards: { label: '默认打卡奖励 JSON', type: 'json' },
  max_children_per_parent: { label: '每家长儿童上限', type: 'number' },
  maintenance_mode: { label: '维护模式', type: 'bool' },
  maintenance_message: { label: '维护提示文案', type: 'text' },
  kid_fallback_encouragement: { label: '默认儿童鼓励语', type: 'text' },
  platform_announcement: { label: '平台公告', type: 'text' }
}

const formItems = computed(() =>
  raw.value.map((r) => {
    const meta = labels[r.key] || { label: r.key, type: 'text' }
    return {
      key: r.key,
      label: meta.label,
      type: meta.type,
      description: r.description,
      value: r.value,
      boolValue: String(r.value).toLowerCase() === 'true',
      numberValue: Number(r.value) || 1
    }
  })
)

const load = async () => {
  loading.value = true
  try {
    raw.value = (await adminApi.getSystemConfig()) as unknown as any[]
  } finally {
    loading.value = false
  }
}

const save = async () => {
  saving.value = true
  try {
    const items = formItems.value.map((item) => {
      let value = item.value
      if (item.type === 'bool') value = item.boolValue ? 'true' : 'false'
      if (item.type === 'number') value = String(item.numberValue)
      return { key: item.key, value, description: item.description }
    })
    raw.value = (await adminApi.updateSystemConfig({ items })) as unknown as any[]
    ElMessage.success('配置已保存')
  } catch (e) {
    ElMessage.error('保存失败')
  } finally {
    saving.value = false
  }
}

onMounted(load)
</script>

<style scoped>
.page-header {
  display: flex;
  justify-content: space-between;
  align-items: center;
  margin-bottom: 20px;
}
.page-header h2 { margin: 0; font-size: 20px; }
.desc { margin-top: 6px; color: #999; font-size: 12px; width: 100%; }
</style>
