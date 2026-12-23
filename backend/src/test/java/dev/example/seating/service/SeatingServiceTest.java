package dev.example.seating.service;

import dev.example.seating.dto.ChangeAction;
import dev.example.seating.dto.SeatChangeRequest;
import dev.example.seating.repository.SeatingRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;

import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.mockito.Mockito.*;

@ExtendWith(MockitoExtension.class)
class SeatingServiceTest {
    @Mock SeatingRepository repository;
    private SeatingService service;

    @BeforeEach
    void setUp() { service = new SeatingService(repository); }

    @Test
    void assignmentCallsStoredProcedureRepository() {
        service.changeSeat(new SeatChangeRequest(ChangeAction.ASSIGN, "18234", 102L));
        verify(repository).assign("18234", 102L);
        verify(repository, never()).clear(anyString());
    }

    @Test
    void clearCallsStoredProcedureRepository() {
        service.changeSeat(new SeatChangeRequest(ChangeAction.CLEAR, "12006", null));
        verify(repository).clear("12006");
    }

    @Test
    void assignmentNeedsSeat() {
        assertThrows(IllegalArgumentException.class,
                () -> service.changeSeat(new SeatChangeRequest(ChangeAction.ASSIGN, "12006", null)));
        verifyNoInteractions(repository);
    }

    @Test
    void clearCannotCarrySeat() {
        assertThrows(IllegalArgumentException.class,
                () -> service.changeSeat(new SeatChangeRequest(ChangeAction.CLEAR, "12006", 103L)));
        verifyNoInteractions(repository);
    }

    @Test
    void floorMustBePositive() {
        assertThrows(IllegalArgumentException.class, () -> service.seats(-1));
        verifyNoInteractions(repository);
    }
}
