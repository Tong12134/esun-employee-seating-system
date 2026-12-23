async function callApi(url, options = {}) {
  const response = await fetch(url, {
    ...options,
    headers: {
      'Content-Type': 'application/json',
      ...options.headers,
    },
  })

  if (!response.ok) {
    const error = await response.json().catch(() => ({}))
    throw new Error(error.message || `操作失敗（HTTP ${response.status}）`)
  }
  if (response.status === 204) return null
  return response.json()
}

export function listEmployees() {
  return callApi('/api/employees')
}

export function listSeats() {
  return callApi('/api/seats')
}

export function saveSeatChange(change) {
  return callApi('/api/seating/changes', {
    method: 'POST',
    body: JSON.stringify(change),
  })
}
