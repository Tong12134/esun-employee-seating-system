package dev.example.seating.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;

public record SeatChangeRequest(
        @NotNull ChangeAction action,
        @NotBlank @Pattern(regexp = "[0-9]{5}", message = "員編須為 5 位數字") String employeeId,
        Long seatSeq
) {}
