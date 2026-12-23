<script setup>
const props = defineProps({
  floors: { type: Array, required: true },
  selectedSeatSeq: { type: Number, default: null },
  pending: { type: Object, default: null },
  selectedEmployeeId: { type: String, default: '' },
  disabled: { type: Boolean, default: false },
})
const emit = defineEmits(['seat-click', 'occupied-seat-click'])

function isCurrentSeat(seat) {
  return seat.seatSeq === props.selectedSeatSeq
}

function canClickOccupiedSeat(seat) {
  if (props.disabled) return false
  // 沒有草稿：即使已經選了某位員工，也可以點其他紅卡切換選人。
  if (!props.pending) return true
  // 待清除（CLEAR）：紅色座位都不能點，必須按下方「取消」。
  if (props.pending.action === 'CLEAR') return false
  // 待換位（ASSIGN）：只有選定員工自己的原座位可以點回撤銷換位。
  return props.pending.action === 'ASSIGN' &&
    isCurrentSeat(seat) && seat.employeeId === props.selectedEmployeeId
}

function occupiedSeatHint(seat) {
  if (props.pending?.action === 'CLEAR') return '待清除，請按下方取消'
  if (props.pending?.action === 'ASSIGN') {
    return isCurrentSeat(seat) && seat.employeeId === props.selectedEmployeeId
      ? '點回原座位取消換位' : '有待送出變更，暫不可切換'
  }
  if (!props.selectedEmployeeId) return '點擊選取員工'
  return isCurrentSeat(seat) ? '目前座位' : '點擊切換員工'
}

function seatLabel(seat) {
  if (seat.status === 'pending') return `待指派 ${seat.employeeId}`
  if (isCurrentSeat(seat)) {
    if (props.pending?.action === 'CLEAR') return `員編 ${seat.employeeId}・待清除`
    if (props.pending?.action === 'ASSIGN') return `員編 ${seat.employeeId}・待搬離`
    return `員編 ${seat.employeeId}`
  }
  if (seat.employeeId) return `員編 ${seat.employeeId}`
  return '空位'
}
</script>

<template>
  <div class="floor-list">
    <section v-for="floor in props.floors" :key="floor.floorNo" class="floor-section">
      <div class="floor-heading">
        <div class="floor-heading__title">
          <h2>{{ floor.floorNo }} 樓</h2>
          <span v-if="floor.role" class="floor-heading__role">{{ floor.role }}</span>
        </div>
        <span class="floor-heading__count">{{ floor.occupiedCount }} / {{ floor.seats.length }} 已安排</span>
      </div>
      <div class="seat-grid">
        <template v-for="seat in floor.seats" :key="seat.seatSeq">
          <!-- 紅色座位：沒有草稿時可自由選員工；換位時可點回原座位；待清除時不可點。 -->
          <button
            v-if="seat.status === 'occupied'"
            :id="`seat-${seat.seatSeq}`"
            type="button"
            class="seat seat--occupied"
            :class="{
              'seat--current': isCurrentSeat(seat),
              'seat--clearing': isCurrentSeat(seat) && props.pending?.action === 'CLEAR',
            }"
            :disabled="!canClickOccupiedSeat(seat)"
            :title="occupiedSeatHint(seat)"
            :aria-label="`${floor.floorNo} 樓座位 ${seat.seatNo}，員編 ${seat.employeeId}。${occupiedSeatHint(seat) || '已佔用'}`"
            @click="emit('occupied-seat-click', seat)"
          >
            <span v-if="isCurrentSeat(seat)" class="seat__badge">目前座位</span>
            <span class="seat__title">座位 {{ seat.seatNo }}</span>
            <span class="seat__state">{{ seatLabel(seat) }}</span>
            <span v-if="canClickOccupiedSeat(seat)" class="seat__hint">{{ occupiedSeatHint(seat) }}</span>
          </button>
          <!-- 只有空位及綠色待指派座位，才整張卡片可點擊。 -->
          <button
            v-else
            :id="`seat-${seat.seatSeq}`"
            type="button"
            class="seat"
            :class="{
              'seat--pending': seat.status === 'pending',
              'seat--vacant': seat.status === 'vacant',
            }"
            :disabled="props.disabled || props.pending?.action === 'CLEAR'"
            :aria-label="`${floor.floorNo} 樓座位 ${seat.seatNo}，${seatLabel(seat)}${props.pending?.action === 'CLEAR' ? '，待清除狀態暫不可點擊' : seat.status === 'pending' ? '，再次點擊取消待指派' : '，點擊安排選定員工'}`"
            :title="props.pending?.action === 'CLEAR' ? '待清除狀態，請按下方「取消」' : seat.status === 'pending' ? '再次點擊可取消待指派' : '點擊以安排選定員工'"
            @click="emit('seat-click', seat)"
          >
            <span class="seat__title">座位 {{ seat.seatNo }}</span>
            <span class="seat__state">{{ seatLabel(seat) }}</span>
          </button>
        </template>
      </div>
    </section>
  </div>
</template>
