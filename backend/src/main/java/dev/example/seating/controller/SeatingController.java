package dev.example.seating.controller;

import dev.example.seating.dto.EmployeeDto;
import dev.example.seating.dto.SeatChangeRequest;
import dev.example.seating.dto.SeatDto;
import dev.example.seating.service.SeatingService;
import jakarta.validation.Valid;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

import java.util.List;

@RestController
@RequestMapping("/api")
public class SeatingController {
    private final SeatingService service;

    public SeatingController(SeatingService service) {
        this.service = service;
    }

    @GetMapping("/employees")
    public List<EmployeeDto> employees() {
        return service.employees();
    }

    @GetMapping("/seats")
    public List<SeatDto> seats(@RequestParam(required = false) Integer floor) {
        return service.seats(floor);
    }

    @PostMapping("/seating/changes")
    public ResponseEntity<Void> changeSeat(@Valid @RequestBody SeatChangeRequest request) {
        service.changeSeat(request);
        return ResponseEntity.noContent().build();
    }
}
