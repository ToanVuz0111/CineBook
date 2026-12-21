SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;
SET XACT_ABORT ON;
IF DB_NAME() NOT LIKE 'CineBook[_]TV4[_]Bench[_]%' OR EXISTS (SELECT 1 FROM dbo.Bookings)
    THROW 52100, 'Use a fresh TV4 benchmark database.', 1;
BEGIN TRANSACTION;
-- 5,000 screenings, 20 bookings per screening. Give every fifth booking two seats.
WITH digits(d) AS (SELECT d FROM (VALUES(0),(1),(2),(3),(4),(5),(6),(7),(8),(9)) v(d))
SELECT a.d + 10*b.d + 100*c.d + 1000*e.d AS n INTO #numbers
FROM digits a CROSS JOIN digits b CROSS JOIN digits c CROSS JOIN digits e;
SELECT SeatId, ROW_NUMBER() OVER(ORDER BY SeatId) AS pos INTO #seats
FROM dbo.Seats WHERE RoomId=1 AND IsActive=1;
IF (SELECT COUNT(*) FROM #seats)<24 THROW 52101,'Expected 24 seats in room 1.',1;
-- Use a dedicated date sequence away from demo screenings. Each posting precedes its screening.
INSERT dbo.Showtimes(MovieId,RoomId,StartUtc,EndUtc,StandardPrice,VipPrice)
SELECT m.MovieId,1,t.startUtc,DATEADD(minute,m.DurationMinutes,t.startUtc),75000,75000
FROM #numbers n JOIN dbo.Movies m ON m.MovieId=1+n.n%9
CROSS APPLY (VALUES(DATEADD(hour,n.n*6,CAST('20400101' AS datetime2)))) t(startUtc)
WHERE n.n<5000;
SELECT ShowtimeId, ROW_NUMBER() OVER(ORDER BY StartUtc)-1 AS seq INTO #shows
FROM dbo.Showtimes WHERE StartUtc>='20400101' AND StartUtc<DATEADD(hour,5000*6,CAST('20400101' AS datetime2));
IF (SELECT COUNT(*) FROM #shows)<>5000 THROW 52102,'Screening fixture mismatch.',1;
INSERT dbo.ShowtimeSeats(ShowtimeId,SeatId,RoomId)
SELECT ShowtimeId,SeatId,1 FROM #shows CROSS JOIN #seats;
DECLARE @customer int=(SELECT UserId FROM dbo.Users WHERE Username='customer01');
INSERT dbo.Bookings(CustomerId,ShowtimeId,BookedUtc,Status)
SELECT @customer,ShowtimeId,DATEADD(minute,CONVERT(int,(seq*20+n)*92*1440/100000),CAST('2026-09-30T17:00:00' AS datetime2)),
       CASE WHEN n%10=0 THEN 'CANCELLED' ELSE 'CONFIRMED' END
FROM #shows CROSS JOIN #numbers WHERE n<20;
SELECT BookingId,ShowtimeId,Status,ROW_NUMBER() OVER(PARTITION BY ShowtimeId ORDER BY BookedUtc,BookingId) AS pos
INTO #bookings FROM dbo.Bookings;
INSERT dbo.Tickets(BookingId,ShowtimeId,SeatId,Price,Status)
SELECT b.BookingId,b.ShowtimeId,s.SeatId,75000,b.Status FROM #bookings b
JOIN #seats s ON s.pos=b.pos OR (b.pos%5=0 AND s.pos=20+b.pos/5);
WITH amounts AS (SELECT BookingId,SUM(Price) amount FROM dbo.Tickets GROUP BY BookingId)
INSERT dbo.Payments(BookingId,PaymentType,Amount,TransactionUtc)
SELECT b.BookingId,p.kind,a.amount,p.posted FROM dbo.Bookings b JOIN amounts a ON a.BookingId=b.BookingId
CROSS APPLY (VALUES('PAYMENT',b.BookedUtc),('REFUND',DATEADD(day,1,b.BookedUtc))) p(kind,posted)
WHERE p.kind='PAYMENT' OR b.Status='CANCELLED';
IF (SELECT COUNT(*) FROM dbo.Tickets)<>120000 OR (SELECT COUNT(*) FROM dbo.Payments)<>110000
    THROW 52103,'Unexpected posting or ticket count.',1;
COMMIT;
UPDATE STATISTICS dbo.Payments WITH FULLSCAN;
UPDATE STATISTICS dbo.Bookings WITH FULLSCAN;
UPDATE STATISTICS dbo.Showtimes WITH FULLSCAN;
