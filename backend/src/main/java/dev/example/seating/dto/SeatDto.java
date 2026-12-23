package dev.example.seating.dto;

public record SeatDto(Long seatSeq, int floorNo, int seatNo,
                      String employeeId, String employeeName) {}
