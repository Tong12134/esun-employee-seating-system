package dev.example.seating.service;

import dev.example.seating.dto.ChangeAction;
import dev.example.seating.dto.EmployeeDto;
import dev.example.seating.dto.SeatChangeRequest;
import dev.example.seating.dto.SeatDto;
import dev.example.seating.repository.SeatingRepository;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.List;

@Service
public class SeatingService {
    private final SeatingRepository repository;

    public SeatingService(SeatingRepository repository) {
        this.repository = repository;
    }

    @Transactional(readOnly = true)
    public List<EmployeeDto> employees() {
        return repository.getEmployees();
    }

    @Transactional(readOnly = true)
    public List<SeatDto> seats(Integer floor) {
        if (floor != null && floor <= 0) {
            throw new IllegalArgumentException("樓層必須為正整數");
        }
        return repository.getSeats(floor);
    }

    // Stored procedure 同時更新 Employee + SeatChangeLog，需由 Spring 管理同一筆交易。
    @Transactional
    public void changeSeat(SeatChangeRequest request) {
        if (request.action() == ChangeAction.ASSIGN) {
            if (request.seatSeq() == null || request.seatSeq() <= 0) {
                throw new IllegalArgumentException("安排座位必須提供有效 seatSeq");
            }
            repository.assign(request.employeeId(), request.seatSeq());
        } else if (request.action() == ChangeAction.CLEAR) {
            if (request.seatSeq() != null) {
                throw new IllegalArgumentException("清除座位時不需提供 seatSeq");
            }
            repository.clear(request.employeeId());
        } else {
            throw new IllegalArgumentException("不支援的操作類型");
        }
    }
}
