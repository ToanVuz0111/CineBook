package com.cinebook.booking;

import java.time.Instant;
import java.util.List;
import tools.jackson.databind.JsonNode;

public final class BookingDtos {
    private BookingDtos() {}
    // Keep the incoming JSON types until validation to prevent numeric/string coercion.
    public record Request(JsonNode showtimeId, JsonNode seatIds, String paymentOutcome) {}
    public record Seat(int seatId, String seatCode, String seatType, long price, boolean available) {}
    public record Inventory(int showtimeId, List<Seat> seats) {}
    public record Ticket(int ticketId, String seatCode, long price) {}
    public record Confirmation(int bookingId, int showtimeId, String status, long totalAmount, List<Ticket> tickets) {}
    public record Summary(int bookingId, int showtimeId, String movieTitle, Instant startTime,
                          Instant bookedUtc, String status, long totalAmount) {}
    public record History(List<Summary> items, int page, int size, long totalElements, long totalPages) {}
    public record Posting(String paymentType, String paymentStatus, long amount, Instant transactionUtc) {}
    public record Detail(Summary booking, List<Ticket> tickets, List<Posting> payments) {}
}
