package dev.example.seating.repository;

import dev.example.seating.dto.EmployeeDto;
import dev.example.seating.dto.SeatDto;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.SqlParameter;
import org.springframework.jdbc.core.namedparam.MapSqlParameterSource;
import org.springframework.jdbc.core.simple.SimpleJdbcCall;
import org.springframework.stereotype.Repository;

import java.sql.Types;
import java.util.List;
import java.util.Map;

@Repository
public class SeatingRepository {
    private final SimpleJdbcCall getEmployees;
    private final SimpleJdbcCall getSeats;
    private final SimpleJdbcCall assignSeat;
    private final SimpleJdbcCall clearSeat;

    public SeatingRepository(JdbcTemplate jdbcTemplate) {
        getEmployees = new SimpleJdbcCall(jdbcTemplate)
                .withProcedureName("sp_get_employees")
                .withoutProcedureColumnMetaDataAccess()
                .returningResultSet("employees", (rs, row) ->
                        new EmployeeDto(rs.getString("EMP_ID"), rs.getString("NAME"),
                                rs.getString("EMAIL"), (Long) rs.getObject("FLOOR_SEAT_SEQ")));

        getSeats = new SimpleJdbcCall(jdbcTemplate)
                .withProcedureName("sp_get_seats")
                .withoutProcedureColumnMetaDataAccess()
                .declareParameters(new SqlParameter("p_floor_no", Types.INTEGER))
                .returningResultSet("seats", (rs, row) ->
                        new SeatDto(rs.getLong("FLOOR_SEAT_SEQ"), rs.getInt("FLOOR_NO"),
                                rs.getInt("SEAT_NO"), rs.getString("EMP_ID"),
                                rs.getString("EMPLOYEE_NAME")));

        assignSeat = new SimpleJdbcCall(jdbcTemplate)
                .withProcedureName("sp_assign_seat")
                .withoutProcedureColumnMetaDataAccess()
                .declareParameters(
                        new SqlParameter("p_emp_id", Types.CHAR),
                        new SqlParameter("p_seat_seq", Types.BIGINT));

        clearSeat = new SimpleJdbcCall(jdbcTemplate)
                .withProcedureName("sp_clear_seat")
                .withoutProcedureColumnMetaDataAccess()
                .declareParameters(new SqlParameter("p_emp_id", Types.CHAR));
    }

    @SuppressWarnings("unchecked")
    public List<EmployeeDto> getEmployees() {
        Map<String, Object> result = getEmployees.execute(new MapSqlParameterSource());
        return (List<EmployeeDto>) result.get("employees");
    }

    @SuppressWarnings("unchecked")
    public List<SeatDto> getSeats(Integer floorNo) {
        Map<String, Object> result = getSeats.execute(
                new MapSqlParameterSource("p_floor_no", floorNo));
        return (List<SeatDto>) result.get("seats");
    }

    public void assign(String employeeId, long seatSeq) {
        assignSeat.execute(new MapSqlParameterSource()
                .addValue("p_emp_id", employeeId)
                .addValue("p_seat_seq", seatSeq));
    }

    public void clear(String employeeId) {
        clearSeat.execute(new MapSqlParameterSource("p_emp_id", employeeId));
    }
}
