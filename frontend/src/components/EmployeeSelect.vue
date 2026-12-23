<script setup>
const props = defineProps({
  employees: { type: Array, required: true },
  modelValue: { type: String, default: '' },
  disabled: { type: Boolean, default: false },
})
const emit = defineEmits(['update:modelValue'])

function handleChange(event) {
  const nextValue = event.target.value
  // 等父層確認沒有未送出的草稿後，才真正更新選取值。
  // 若使用者在確認視窗按「取消」，原下拉選項就會維持不變。
  event.target.value = props.modelValue
  emit('update:modelValue', nextValue)
}
</script>

<template>
  <label class="field-label" for="employee-select">要安排座位的員工</label>
  <select
    id="employee-select"
    :value="props.modelValue"
    :disabled="props.disabled"
    @change="handleChange"
  >
    <option value="">請選擇員工</option>
    <option v-for="employee in props.employees" :key="employee.employeeId" :value="employee.employeeId">
      {{ employee.employeeId }} — {{ employee.name }}
    </option>
  </select>
</template>
