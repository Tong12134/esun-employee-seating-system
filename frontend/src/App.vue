<script setup>
import { computed, nextTick, onMounted, ref } from 'vue'
import EmployeeSelect from './components/EmployeeSelect.vue'
import SeatGrid from './components/SeatGrid.vue'
import { listEmployees, listSeats, saveSeatChange } from './services/seatingApi.js'

const employees = ref([])
const seats = ref([])
const selectedEmployeeId = ref('')
const selectedFloor = ref('all')
const pending = ref(null)
const loading = ref(false)
const saving = ref(false)
const error = ref('')
const success = ref('')

const selectedEmployee = computed(() =>
  employees.value.find((employee) => employee.employeeId === selectedEmployeeId.value),
)

const currentSeat = computed(() => {
  if (selectedEmployee.value?.seatSeq == null) return null
  return seats.value.find((seat) => seat.seatSeq === selectedEmployee.value.seatSeq) ?? null
})

const floors = computed(() =>
  [...new Set(seats.value.map((seat) => seat.floorNo))].sort((a, b) => a - b),
)

// 暫存狀態只改變預覽；真正的原座位在成功送出前仍顯示為已佔用。
const displayedSeats = computed(() => seats.value.map((seat) => {
  const draft = { ...seat, status: seat.employeeId ? 'occupied' : 'vacant' }
  if (pending.value?.action === 'ASSIGN' && seat.seatSeq === pending.value.seatSeq) {
    const employee = employees.value.find((item) => item.employeeId === pending.value.employeeId)
    draft.employeeId = pending.value.employeeId
    draft.employeeName = employee?.name ?? null
    draft.status = 'pending'
  }
  return draft
}))

// 選擇其他樓層時，保留原座位所在樓層，讓跨樓層換位可以同時對照。
// 如有未送出的跨樓層變更，也確保綠色待指派座位不會因調整篩選而消失。
const visibleFloors = computed(() => {
  const showAll = selectedFloor.value === 'all'
  const originalFloor = currentSeat.value?.floorNo ?? null
  const selectedFloorNo = showAll ? null : Number(selectedFloor.value)
  const pendingSeat = pending.value?.action === 'ASSIGN'
    ? seats.value.find((seat) => seat.seatSeq === pending.value.seatSeq)
    : null
  const pendingFloor = pendingSeat?.floorNo ?? null

  const floorNumbers = showAll
    ? floors.value
    : [originalFloor, selectedFloorNo, pendingFloor].filter((value) => value != null)
  const distinctFloors = [...new Set(floorNumbers)]
  // 原樓層優先，方便一眼對照；其餘樓層按樓層編號排列。
  if (!showAll && originalFloor != null) {
    distinctFloors.sort((a, b) => a === originalFloor ? -1 : b === originalFloor ? 1 : a - b)
  } else {
    distinctFloors.sort((a, b) => a - b)
  }

  return distinctFloors.map((floorNo) => {
    let role = ''
    if (!showAll && distinctFloors.length > 1) {
      if (floorNo === originalFloor) role = '原座位樓層'
      else if (floorNo === pendingFloor) role = '待指派樓層'
      else if (floorNo === selectedFloorNo) role = '目前檢視樓層'
    }
    return {
      floorNo,
      role,
      seats: displayedSeats.value.filter((seat) => seat.floorNo === floorNo),
      // 尚未送出的綠色座位不計入已安排數量。
      occupiedCount: seats.value.filter((seat) => seat.floorNo === floorNo && seat.employeeId).length,
    }
  })
})

const pendingDescription = computed(() => {
  if (!pending.value) return ''
  const employee = employees.value.find((item) => item.employeeId === pending.value.employeeId)
  const label = employee ? `${employee.employeeId}（${employee.name}）` : pending.value.employeeId
  if (pending.value.action === 'CLEAR') {
    return `清除 ${label} 在 ${currentSeat.value?.floorNo ?? '?'} 樓座位 ${currentSeat.value?.seatNo ?? '?'} 的安排`
  }
  const target = seats.value.find((seat) => seat.seatSeq === pending.value.seatSeq)
  const destination = `${target?.floorNo ?? '?'} 樓座位 ${target?.seatNo ?? '?'}`
  return currentSeat.value
    ? `將 ${label} 從 ${currentSeat.value.floorNo} 樓座位 ${currentSeat.value.seatNo} 移至 ${destination}`
    : `將 ${label} 安排至 ${destination}`
})

async function reload() {
  loading.value = true
  error.value = ''
  try {
    const [employeeList, seatList] = await Promise.all([listEmployees(), listSeats()])
    employees.value = employeeList
    seats.value = seatList
  } catch (e) {
    error.value = e.message || '資料讀取失敗'
  } finally {
    loading.value = false
  }
}

function confirmDiscardDraft(actionName) {
  if (!pending.value) return true
  return window.confirm(
    `目前有 1 筆尚未送出的座位變更：\n${pendingDescription.value}\n\n${actionName}會放棄這筆變更，確定繼續嗎？`,
  )
}

async function refresh() {
  // 清除草稿須由下方「取消」或「確認送出」處理，不允許重新整理間接放棄。
  if (pending.value?.action === 'CLEAR') return
  if (!confirmDiscardDraft('重新整理')) return
  pending.value = null
  success.value = ''
  await reload()
}

async function focusCurrentSeat() {
  if (!currentSeat.value) return
  // 如果原座位不在目前篩選的樓層，就先切換樓層再定位。
  selectedFloor.value = String(currentSeat.value.floorNo)
  await nextTick()
  document.getElementById(`seat-${currentSeat.value.seatSeq}`)
    ?.scrollIntoView({ behavior: 'smooth', block: 'center', inline: 'nearest' })
}

// 唯一的選人入口：下拉選單與紅色座位都透過這個函式，避免遺漏未送出提醒。
async function selectEmployee(value, source = 'dropdown') {
  if (loading.value || saving.value || pending.value?.action === 'CLEAR') return false
  if (value === selectedEmployeeId.value) {
    if (source === 'seat') {
      await nextTick()
      document.getElementById('employee-summary')?.scrollIntoView({ behavior: 'smooth', block: 'center' })
    }
    return true
  }
  if (!confirmDiscardDraft('切換員工')) return false

  selectedEmployeeId.value = value
  pending.value = null
  error.value = ''
  success.value = ''

  if (!currentSeat.value) {
    // 未安排座位：清除上一位員工的單樓層篩選。
    selectedFloor.value = 'all'
  } else if (source === 'seat') {
    // 點紅色座位：直接選定員工並帶回資訊卡，好操作換位或清除。
    selectedFloor.value = String(currentSeat.value.floorNo)
    await nextTick()
    document.getElementById('employee-summary')?.scrollIntoView({ behavior: 'smooth', block: 'center' })
  } else {
    // 下拉選單：顯示原樓層並自動定位原座位。
    await focusCurrentSeat()
  }
  return true
}

async function onEmployeeChange(value) {
  await selectEmployee(value, 'dropdown')
}

// 紅色座位操作規則：
// 1. 沒有待送出草稿：不論是否已選員工，都能點紅卡選取／切換員工。
// 2. 正在預覽換位（ASSIGN）：只有自己的原座位可點回，撤銷換位預覽。
// 3. 正在預覽清除（CLEAR）：所有紅卡都不可操作，只能用下方「取消」撤銷清除。
async function onOccupiedSeatClick(seat) {
  if (loading.value || saving.value || !seat?.employeeId) return

  if (!pending.value) {
    await selectEmployee(seat.employeeId, 'seat')
    return
  }

  if (
    pending.value.action === 'ASSIGN' &&
    seat.employeeId === selectedEmployeeId.value &&
    currentSeat.value?.seatSeq === seat.seatSeq
  ) {
    // 點回自己的原座位只取消尚未送出的換位預覽；不更新資料庫。
    pending.value = null
    error.value = ''
    success.value = ''
  }
}

async function onSeatClick(seat) {
  // 清除座位草稿只能透過下方的「取消」復原，不能用點選座位繞過。
  if (loading.value || saving.value || pending.value?.action === 'CLEAR' || seat.status === 'occupied') return

  error.value = ''
  success.value = ''

  // 再點一次綠色待指派座位，可取消這一筆預覽。
  if (seat.status === 'pending') {
    pending.value = null
    return
  }

  if (!selectedEmployeeId.value) {
    error.value = '請先選擇員工，或直接點擊紅色座位選取原本的員工。'
    return
  }
  pending.value = {
    action: 'ASSIGN',
    employeeId: selectedEmployeeId.value,
    seatSeq: seat.seatSeq,
  }
}

function focusSubmitPanel() {
  document.getElementById('submit-panel')?.scrollIntoView({ behavior: 'smooth', block: 'center' })
}

function formatSuccessMessage(change, employee, previousSeat, destinationSeat) {
  const person = `${employee?.employeeId ?? change.employeeId}（${employee?.name ?? '未知姓名'}）`
  if (change.action === 'CLEAR') {
    return `已成功清除員工 ${person} 在 ${previousSeat?.floorNo ?? '?'} 樓座位 ${previousSeat?.seatNo ?? '?'} 的座位安排。`
  }
  const destination = `${destinationSeat?.floorNo ?? '?'} 樓座位 ${destinationSeat?.seatNo ?? '?'}`
  return previousSeat
    ? `已成功將員工 ${person} 從 ${previousSeat.floorNo} 樓座位 ${previousSeat.seatNo} 移至 ${destination}。`
    : `已成功將員工 ${person} 安排至 ${destination}。`
}

function requestClearSeat() {
  if (!selectedEmployee.value || !currentSeat.value || loading.value || saving.value) return
  if (pending.value && !confirmDiscardDraft('改為清除座位')) return
  pending.value = { action: 'CLEAR', employeeId: selectedEmployee.value.employeeId }
  error.value = ''
  success.value = ''
}

async function submit() {
  if (!pending.value || saving.value || loading.value) return

  // 清除屬於破壞性操作：按「送出」後仍需明確二次確認。
  if (pending.value.action === 'CLEAR') {
    const employee = employees.value.find((item) => item.employeeId === pending.value.employeeId)
    const confirmed = window.confirm(
      `確定要清除 ${employee?.employeeId ?? ''}（${employee?.name ?? ''}）目前的座位嗎？\n確認後將立即寫入資料庫。`,
    )
    if (!confirmed) return
  }

  // 送出前先保留員工及座位快照：reload() 後舊座位已經改變。
  const change = { ...pending.value }
  const employee = employees.value.find((item) => item.employeeId === change.employeeId)
  const previousSeat = currentSeat.value ? { ...currentSeat.value } : null
  const destinationSeat = change.action === 'ASSIGN'
    ? seats.value.find((seat) => seat.seatSeq === change.seatSeq)
    : null

  saving.value = true
  error.value = ''
  success.value = ''
  try {
    await saveSeatChange(change)
    pending.value = null
    await reload()
    if (!error.value) {
      success.value = formatSuccessMessage(change, employee, previousSeat, destinationSeat)
      if (change.action === 'ASSIGN' && currentSeat.value) {
        selectedFloor.value = String(currentSeat.value.floorNo)
      }
      // 成功訊息留在送出區，不會因為自動定位座位而被捲出畫面。
      await nextTick()
      focusSubmitPanel()
    }
  } catch (e) {
    error.value = e.message || '送出失敗，請重新整理後再試。'
    // 失敗時保留草稿，供使用者取消或重新選擇。
  } finally {
    saving.value = false
  }
}

onMounted(reload)
</script>

<template>
  <main class="page">
    <header class="page-header">
      <div class="eyebrow">Employee Seating Management</div>
      <h1>員工座位安排系統</h1>
      <p>尚未開始座位異動時，可直接點紅色座位切換員工；換位中點回原座位可取消換位，待清除則需使用「取消」。</p>
    </header>

    <section class="toolbar card" aria-label="座位安排設定">
      <div class="form-field">
        <EmployeeSelect
          :employees="employees"
          :model-value="selectedEmployeeId"
          :disabled="loading || saving || pending?.action === 'CLEAR'"
          @update:model-value="onEmployeeChange"
        />
      </div>
      <div class="form-field form-field--short">
        <label class="field-label" for="floor-select">篩選樓層</label>
        <select id="floor-select" v-model="selectedFloor" :disabled="loading || saving">
          <option value="all">所有樓層</option>
          <option v-for="floor in floors" :key="floor" :value="String(floor)">{{ floor }} 樓</option>
        </select>
      </div>
      <button class="button button--secondary" type="button" :disabled="loading || saving || pending?.action === 'CLEAR'" @click="refresh">
        重新整理
      </button>
    </section>

    <!-- 員工資訊獨立於 toolbar，切換員工不會讓兩個下拉選單上下跳動。 -->
    <section v-if="selectedEmployee" id="employee-summary" class="employee-summary card" aria-label="選定員工目前座位">
      <div class="employee-summary__details">
        <div class="employee-summary__label">已選擇員工：{{ selectedEmployee.employeeId }} — {{ selectedEmployee.name }}</div>
        <template v-if="currentSeat">
          <div class="employee-summary__seat">
            <span class="employee-summary__pin" aria-hidden="true">●</span>
            <strong>目前座位：{{ currentSeat.floorNo }} 樓・座位 {{ currentSeat.seatNo }}</strong>
            <span class="employee-summary__badge">已安排</span>
          </div>
          <p v-if="pending?.action === 'CLEAR'" class="employee-summary__hint">目前為待清除狀態，請按下方「取消」放棄清除；點擊座位不會取消。</p>
          <p v-else class="employee-summary__hint">原座位以金色外框標示；點灰色空位可換位，送出前點回原座位可取消換位。</p>
        </template>
        <template v-else>
          <strong class="employee-summary__empty">目前尚未安排座位</strong>
          <p class="employee-summary__hint">請選擇下方灰色空位安排座位。</p>
        </template>
      </div>
      <div v-if="currentSeat" class="employee-summary__actions">
        <button class="button button--secondary" type="button" :disabled="loading || saving" @click="focusCurrentSeat">
          定位原座位
        </button>
        <button class="button button--danger" type="button"
          :disabled="loading || saving || pending?.action === 'CLEAR'"
          @click="requestClearSeat">
          {{ pending?.action === 'CLEAR' ? '已加入待清除' : '清除座位' }}
        </button>
      </div>
    </section>

    <div class="legend" aria-label="顏色說明">
      <span><i class="legend__swatch legend__swatch--vacant" /> 空位（可選）</span>
      <span><i class="legend__swatch legend__swatch--occupied" /> 已佔用（沒有待送出變更時可點擊選人）</span>
      <span><i class="legend__swatch legend__swatch--pending" /> 待指派</span>
      <span><i class="legend__swatch legend__swatch--current" /> 選定員工的原座位</span>
    </div>

    <div v-if="error" class="alert alert--error" role="alert">{{ error }}</div>
    <div v-if="loading" class="empty-state">正在讀取座位資料…</div>

    <SeatGrid v-else
      :floors="visibleFloors"
      :disabled="saving"
      :selected-seat-seq="currentSeat?.seatSeq ?? null"
      :pending="pending"
      :selected-employee-id="selectedEmployeeId"
      @seat-click="onSeatClick"
      @occupied-seat-click="onOccupiedSeatClick"
    />

    <section id="submit-panel" class="submit-panel card" :class="{ 'submit-panel--active': !!pending }" aria-label="提交變更">
      <div class="submit-panel__content">
        <div class="submit-panel__heading">
          <strong>待送出變更</strong>
          <span v-if="pending" class="submit-panel__badge">1 筆待確認</span>
        </div>
        <p v-if="pending" class="submit-panel__description">{{ pendingDescription }}</p>
        <p v-else-if="!success" class="muted">尚未選擇要修改的座位</p>
        <p v-if="pending?.action === 'CLEAR'" class="warning-text">清除前將再次確認；若要放棄清除請按「取消」。</p>
        <p v-else-if="pending" class="muted">目前僅是預覽，送出成功後才會更新資料庫。</p>
        <p v-if="success" class="submit-panel__success" role="status">✓ {{ success }}</p>
      </div>
      <div class="actions">
        <button class="button button--secondary" type="button" :disabled="!pending || saving" @click="pending = null">
          取消
        </button>
        <button class="button button--primary" type="button" :disabled="!pending || saving || loading" @click="submit">
          {{ saving ? '儲存中…' : pending ? '確認送出變更' : '送出' }}
        </button>
      </div>
    </section>
    <p class="footer-note">本頁為示範練習介面。資料由後端 Stored Procedure 讀取與保存。</p>
  </main>
</template>
