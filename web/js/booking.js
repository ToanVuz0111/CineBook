import {api} from "./api.js";

const el = id => document.getElementById(id);
const money = value => new Intl.NumberFormat("en", {style: "currency", currency: "VND"}).format(value);
const time = value => new Date(value).toLocaleString();
const selected = new Map();
let page = 0, historyVersion = 0, detailVersion = 0, selectionVersion = 0;
function message(error) {
    return ({
        PAYMENT_FAILED: "Simulated payment failed. No tickets were issued.",
        SEAT_UNAVAILABLE: "A selected seat is no longer available. Choose again.",
        SHOWTIME_STARTED: "This showtime has already started.",
        SHOWTIME_CANCELLED: "This showtime has been cancelled."
    })[error.code] || ({
        0: "Connection interrupted. Check your connection.",
        400: "Check your selection.", 401: "Your session has expired. Please sign in.",
        403: "Access denied.", 404: "The requested resource is unavailable.",
        409: "The booking conflicts with the current showtime.",
        503: "The service is temporarily unavailable."
    })[error.status] || "Unable to complete this request.";
}
function line(parent, text) {
    const row = document.createElement("p");
    row.textContent = text;
    parent.append(row);
}
function estimate() {
    const seats = [...selected.values()];
    const total = seats.reduce((sum, seat) => sum + seat.price, 0);
    const codes = seats.map(seat => seat.seatCode).join(", ");
    el("estimate").textContent = selected.size + " selected" + (codes ? " (" + codes + ")" : "")
        + " · Estimated total " + money(total);
    el("buy").disabled = selected.size === 0;
}
function clearSeats() {
    selected.clear();
    el("seats").replaceChildren();
    estimate();
}
async function loadSeats() {
    const version = ++selectionVersion;
    clearSeats();
    const show = el("show").value;
    if (!show) return;
    el("purchase-status").textContent = "Loading seats…";
    try {
        const {seats} = await api("/api/showtimes/" + encodeURIComponent(show) + "/seats");
        if (version !== selectionVersion) return;
        for (const seat of seats) {
            const label = document.createElement("label");
            label.className = "border rounded p-2";
            const check = document.createElement("input");
            check.type = "checkbox";
            check.disabled = !seat.available;
            check.onchange = () => {
                if (check.checked) selected.set(seat.seatId,seat);
                else selected.delete(seat.seatId);
                estimate();
            };
            label.append(check, " " + seat.seatCode + " · " + seat.seatType + " · " + money(seat.price)
                + " · " + (seat.available ? "Available" : "Unavailable"));
            el("seats").append(label);
        }
        el("purchase-status").textContent = seats.length ? "" : "No seats for this showtime.";
    } catch (error) { if (version === selectionVersion) el("purchase-status").textContent = message(error); }
}
async function loadShows() {
    const version = ++selectionVersion;
    clearSeats();
    el("show").replaceChildren(new Option("Choose a showtime",""));
    const movie = el("movie").value;
    el("purchase-status").textContent = movie ? "Loading showtimes…" : "";
    if (!movie) return;
    try {
        const data = await api("/api/showtimes?movieId=" + encodeURIComponent(movie));
        if (version !== selectionVersion) return;
        const shows = (data.items ?? data).filter(s => s.status === "SCHEDULED" && Date.parse(s.startTime) > Date.now());
        for (const s of shows) el("show").add(new Option(time(s.startTime),s.showtimeId));
        el("purchase-status").textContent = shows.length ? "" : "No upcoming showtimes.";
    } catch (error) { if (version === selectionVersion) el("purchase-status").textContent = message(error); }
}
async function loadMovies() {
    el("movie").replaceChildren(new Option("Choose a movie",""));
    el("purchase-status").textContent = "Loading movies…";
    try {
        let index = 0;
        while (true) {
            const data = await api("/api/movies?page=" + index + "&size=100&status=ACTIVE");
            for (const m of data.items) el("movie").add(new Option(m.title,m.movieId));
            if (++index >= data.totalPages || !data.items.length) break;
        }
        el("purchase-status").textContent = el("movie").length > 1 ? "" : "No movies available.";
    } catch (error) { el("purchase-status").textContent = "Movie catalog unavailable. " + message(error); }
}
function tickets(parent, rows) {
    for (const t of rows) line(parent,"Ticket #" + t.ticketId + " · " + t.seatCode + " · " + money(t.price));
}
async function detail(id) {
    const version = ++detailVersion;
    const panel = el("detail");
    panel.textContent = "Loading detail…";
    try {
        const data = await api("/api/bookings/" + encodeURIComponent(id));
        if (version !== detailVersion) return;
        const b = data.booking;
        panel.replaceChildren();
        line(panel,b.movieTitle + " · Showtime #" + b.showtimeId + " · " + time(b.startTime));
        line(panel,"Booking #" + id + " · " + b.status + " · " + money(b.totalAmount));
        tickets(panel,data.tickets);
        for (const p of data.payments) line(panel,p.paymentType + " · " + p.paymentStatus + " · " + money(p.amount) + " · " + time(p.transactionUtc));
    } catch (error) { if (version === detailVersion) panel.textContent = message(error); }
}
async function history(target) {
    const version = ++historyVersion;
    const panel = el("history");
    panel.textContent = "Loading history…";
    el("prev").disabled = el("next").disabled = true;
    try {
        const data = await api("/api/bookings/me?page=" + target + "&size=20");
        if (version !== historyVersion) return;
        page = data.page;
        panel.textContent = data.items.length ? "" : "No bookings found.";
        for (const b of data.items) {
            const button = document.createElement("button");
            button.className = "btn btn-outline-light d-block my-2";
            button.textContent = "#" + b.bookingId + " · " + b.movieTitle + " · " + time(b.startTime) + " · " + b.status + " · " + money(b.totalAmount);
            button.onclick = () => detail(b.bookingId);
            panel.append(button);
        }
        el("prev").disabled = page === 0;
        el("next").disabled = page + 1 >= data.totalPages;
    } catch (error) { if (version === historyVersion) panel.textContent = message(error); }
}
el("buy").onclick = async () => {
    const panel = el("purchase-status");
    if (!selected.size || el("purchase").disabled) return;
    el("purchase").disabled = true;
    panel.textContent = "Submitting booking…";
    try {
        const booking = await api("/api/bookings",{method:"POST",body:{
            showtimeId:Number(el("show").value), seatIds:[...selected.keys()], paymentOutcome:el("outcome").value
        }});
        await loadSeats();
        line(panel,"Booking #" + booking.bookingId + " · " + booking.status + " · " + money(booking.totalAmount));
        tickets(panel,booking.tickets);
        const view = document.createElement("button");
        view.className = "btn btn-outline-light";
        view.textContent = "View booking detail";
        view.onclick = () => {
            detail(booking.bookingId);
            el("detail").scrollIntoView();
        };
        panel.append(view);
        await history(0);
    } catch (error) {
        await loadSeats();
        line(panel,message(error));
        if (!error.status || error.status >= 500) line(panel,"Check your booking history before submitting again.");
    } finally { el("purchase").disabled = false; }
};
el("movie").onchange = loadShows;
el("show").onchange = loadSeats;
el("reload").onclick = () => history(0);
el("prev").onclick = () => history(page-1);
el("next").onclick = () => history(page+1);
loadMovies();
history(0);
