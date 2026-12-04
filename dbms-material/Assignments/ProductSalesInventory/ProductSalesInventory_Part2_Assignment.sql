
-- -- Hadi

/*
PRODUCT SALES AND INVENTORY - PART 2: EXTENSIONS
24 tasks / 100 points. Reuse the same database, not a new invented schema.
Run after Part 1, or install Part 1 reference objects on a clean baseline.
Mutations default to rollback. DDL persists. Record environment and all evidence.
Every task below identifies its Part 1 predecessor. Do not run instructor solutions
until you have attempted the tasks. Read the background's privilege labels.
*/
USE ProductSalesInventory;
GO
/*
GUIDE A - EXISTS asks whether a matching row exists without multiplying rows:
SELECT s.SupplierCode FROM dbo.Supplier s
WHERE EXISTS (SELECT 1 FROM rel.SupplierProduct x WHERE x.SupplierId=s.SupplierId);
A scalar nested query can return one aggregate:
SELECT SupplierCode FROM dbo.Supplier
WHERE LeadTimeDays > (SELECT AVG(CONVERT(decimal(10,2),LeadTimeDays)) FROM dbo.Supplier);
https://learn.microsoft.com/en-us/sql/t-sql/language-elements/exists-transact-sql
https://learn.microsoft.com/en-us/sql/relational-databases/performance/subqueries
*/
-- P2.01 [4; extends P1.05/22] Using NOT EXISTS, return OrderNumber for orders
-- with NO shipment. Sort by OrderNumber. Explain why NOT IN can misbehave with NULLs.

SELECT so.OrderNumber
FROM dbo.SalesOrder AS so
WHERE NOT EXISTS
(
    SELECT 1
    FROM rel.SalesOrderShipment AS sos
    WHERE sos.SalesOrderId = so.SalesOrderId
)
ORDER BY so.OrderNumber;

-- Sanity check
SELECT COUNT(*) AS OrdersWithoutShipment
FROM dbo.SalesOrder AS so
WHERE NOT EXISTS
(
    SELECT 1
    FROM rel.SalesOrderShipment AS sos
    WHERE sos.SalesOrderId = so.SalesOrderId
);

-- P2.02 [4; extends P1.04/21] Use a nested aggregate query to return CustomerCode,
-- SalesAmount for customers above the mean customer sales amount, ordered by
-- SalesAmount DESC, CustomerCode. Define the mean over ALL customers including zero.

/*
GUIDE B - CTE names an intermediate result; window functions preserve row grain:
WITH SupplierRanking AS
(
 SELECT SupplierCode,LeadTimeDays,
        DENSE_RANK() OVER(ORDER BY LeadTimeDays DESC) AS LeadTimeRank
 FROM dbo.Supplier
)
SELECT * FROM SupplierRanking ORDER BY LeadTimeRank,SupplierCode;
https://learn.microsoft.com/en-us/sql/t-sql/queries/with-common-table-expression-transact-sql
https://learn.microsoft.com/en-us/sql/t-sql/queries/select-over-clause-transact-sql
https://learn.microsoft.com/en-us/sql/t-sql/functions/lag-transact-sql
https://learn.microsoft.com/en-us/sql/t-sql/functions/dense-rank-transact-sql
*/

WITH CustomerSales AS
(
    SELECT c.CustomerCode, COALESCE(SUM(sd.LineAmount), 0) AS SalesAmount
    FROM dbo.Customer AS c
    LEFT JOIN rel.CustomerSalesOrder AS cso ON cso.CustomerId = c.CustomerId
    LEFT JOIN dbo.SalesOrder AS so ON so.SalesOrderId = cso.SalesOrderId
    LEFT JOIN rel.SalesOrderSalesOrderLine AS solr ON solr.SalesOrderId = so.SalesOrderId
    LEFT JOIN dbo.SalesOrderLine AS sol ON sol.SalesOrderLineId = solr.SalesOrderLineId
    LEFT JOIN reporting.v_SalesDetail AS sd ON sd.OrderNumber = so.OrderNumber
          AND sd.ProductCode =
           (
               SELECT p.ProductCode
               FROM rel.ProductSalesOrderLine AS ps
               INNER JOIN dbo.Product AS p ON p.ProductId = ps.ProductId
               WHERE ps.SalesOrderLineId = sol.SalesOrderLineId
           )
    GROUP BY c.CustomerCode
)
SELECT CustomerCode, SalesAmount
FROM CustomerSales
WHERE SalesAmount >
(
    SELECT AVG(CONVERT(decimal(19,4), SalesAmount))
    FROM CustomerSales
)
ORDER BY SalesAmount DESC, CustomerCode;

-- Sanity check
WITH CustomerSales AS
(
    SELECT c.CustomerCode, COALESCE(SUM(sd.LineAmount), 0) AS SalesAmount
    FROM dbo.Customer AS c
    LEFT JOIN reporting.v_SalesDetail AS sd ON sd.CustomerCode = c.CustomerCode
    GROUP BY c.CustomerCode
)
SELECT COUNT(*) AS CustomerCount, AVG(CONVERT(decimal(19,4), SalesAmount)) AS MeanSales,
       MIN(SalesAmount) AS MinimumSales
FROM CustomerSales;

-- P2.03 [4; extends P1.04] Return MonthStart, SalesAmount, PreviousMonthSales,
-- ChangeAmount using a monthly CTE and LAG. First observed month has NULL
-- PreviousMonthSales and ChangeAmount. State that absent months are not synthesized.

WITH MonthlySales AS
(
    SELECT DATEFROMPARTS(YEAR(OrderedAt), MONTH(OrderedAt), 1) AS MonthStart,
           SUM(LineAmount) AS SalesAmount
    FROM reporting.v_SalesDetail
    GROUP BY
        DATEFROMPARTS(YEAR(OrderedAt), MONTH(OrderedAt), 1)
),
MonthlyComparison AS
(
    SELECT MonthStart, SalesAmount,
           LAG(SalesAmount) OVER (ORDER BY MonthStart) AS PreviousMonthSales
    FROM MonthlySales
)
SELECT MonthStart, SalesAmount, PreviousMonthSales,
       SalesAmount - PreviousMonthSales AS ChangeAmount
FROM MonthlyComparison
ORDER BY MonthStart;

-- Sanity check
SELECT DATEFROMPARTS(YEAR(OrderedAt), MONTH(OrderedAt), 1) AS MonthStart,
       SUM(LineAmount) AS SalesAmount
FROM reporting.v_SalesDetail
GROUP BY DATEFROMPARTS(YEAR(OrderedAt), MONTH(OrderedAt), 1)
ORDER BY MonthStart;

-- P2.04 [4; extends P1.24] Return MonthStart, ProductCode, SalesAmount, SalesRank
-- for the top THREE dense ranks per month. Include ties; deterministic final
-- ordering MonthStart, SalesRank, ProductCode.

WITH ProductMonthlySales AS
(
    SELECT DATEFROMPARTS(YEAR(OrderedAt), MONTH(OrderedAt), 1) AS MonthStart,
           ProductCode, SUM(LineAmount) AS SalesAmount
    FROM reporting.v_SalesDetail
    GROUP BY DATEFROMPARTS(YEAR(OrderedAt), MONTH(OrderedAt), 1), ProductCode
),
RankedSales AS
(
    SELECT MonthStart, ProductCode, SalesAmount, DENSE_RANK() OVER
        (
            PARTITION BY MonthStart
            ORDER BY SalesAmount DESC
        ) AS SalesRank
    FROM ProductMonthlySales
)
SELECT MonthStart, ProductCode, SalesAmount, SalesRank
FROM RankedSales
WHERE SalesRank <= 3
ORDER BY MonthStart, SalesRank, ProductCode;

-- Sanity check
SELECT MonthStart, MAX(SalesRank) AS HighestReturnedRank
FROM
(
    SELECT
        DATEFROMPARTS(YEAR(OrderedAt), MONTH(OrderedAt), 1) AS MonthStart,
        ProductCode, DENSE_RANK() OVER
        (
            PARTITION BY
                DATEFROMPARTS(YEAR(OrderedAt), MONTH(OrderedAt), 1)
            ORDER BY SUM(LineAmount) DESC
        ) AS SalesRank
    FROM reporting.v_SalesDetail
    GROUP BY
        DATEFROMPARTS(YEAR(OrderedAt), MONTH(OrderedAt), 1),
        ProductCode
) AS x
WHERE SalesRank <= 3
GROUP BY MonthStart;

-- P2.05 [4; extends P1.21] As of 2011-07-31, return OrderNumber, AgeDays, Balance,
-- AgingBucket ('0-30','31-60','61+') for positive balances. Use a CTE and CASE.
-- This is a fixed-date baseline report, not a general historical payment reconstruction.

WITH OpenOrders AS
(
    SELECT so.OrderNumber, DATEDIFF(DAY, OrderedAt, '2011-07-31') AS AgeDays, Balance
    FROM reporting.v_OrderBalance
    INNER JOIN dbo.SalesOrder AS so ON so.OrderNumber = reporting.v_OrderBalance.OrderNumber
    WHERE Balance > 0
),
Aging AS
(
    SELECT OrderNumber, AgeDays, Balance,
        CASE
            WHEN AgeDays BETWEEN 0 AND 30 THEN '0-30'
            WHEN AgeDays BETWEEN 31 AND 60 THEN '31-60'
            ELSE '61+'
        END AS AgingBucket
    FROM OpenOrders
)
SELECT OrderNumber, AgeDays, Balance, AgingBucket
FROM Aging
WHERE AgeDays >= 0
ORDER BY AgeDays, OrderNumber;

-- Sanity check
SELECT *
FROM reporting.v_OrderBalance
WHERE Balance > 0
ORDER BY Balance DESC;

-- P2.06 [4; extends P1.06] For MAIN/product 85123A return OccurredAt,
-- MovementCode, QuantityChange, RunningQuantity. Use SUM OVER with an explicit
-- ROWS frame and tie-break by StockMovementId. Explain transaction ordering.

/*
GUIDE C - transaction error handling:
SET XACT_ABORT ON;
BEGIN TRY
 BEGIN TRANSACTION;
 UPDATE dbo.Supplier SET LeadTimeDays=LeadTimeDays WHERE SupplierCode='HEARTH';
 COMMIT;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK;
 THROW;
END CATCH;
https://learn.microsoft.com/en-us/sql/t-sql/language-elements/try-catch-transact-sql
https://learn.microsoft.com/en-us/sql/t-sql/functions/xact-state-transact-sql
https://learn.microsoft.com/en-us/sql/t-sql/language-elements/throw-transact-sql
*/

SELECT sm.OccurredAt, sm.MovementCode, sm.QuantityChange,
       SUM(sm.QuantityChange) OVER
    (
        ORDER BY sm.OccurredAt, sm.StockMovementId
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS RunningQuantity
FROM dbo.StockMovement AS sm
INNER JOIN rel.ProductStockMovement AS psm ON psm.StockMovementId = sm.StockMovementId
INNER JOIN dbo.Product AS p ON p.ProductId = psm.ProductId
INNER JOIN rel.WarehouseStockMovement AS wsm ON wsm.StockMovementId = sm.StockMovementId
INNER JOIN dbo.Warehouse AS w ON w.WarehouseId = wsm.WarehouseId
WHERE p.ProductCode = '85123A' AND
      w.WarehouseCode = 'MAIN'
ORDER BY sm.OccurredAt, sm.StockMovementId;

-- Sanity check
SELECT QuantityOnHand
FROM reporting.v_StockOnHand
WHERE ProductCode = '85123A' AND
      WarehouseCode = 'MAIN';
GO
-- P2.07 [4; extends P1.07/12] Create student.usp_CreateSingleLineOrder
-- (@OrderNumber varchar(30),@CustomerCode varchar(30),@ProductCode varchar(30),
-- @Quantity int,@UnitPrice decimal(12,4),@OrderedAt datetime2(0)).
-- Validate inputs and existing active product/customer. Atomically create header,
-- line, CustomerSalesOrder, SalesOrderSalesOrderLine, ProductSalesOrderLine.
-- Return SalesOrderId, SalesOrderLineId. It accepts backorders; it does not reserve stock.
-- Support an ambient caller transaction using a savepoint; reject doomed transactions.

CREATE OR ALTER PROCEDURE student.usp_CreateSingleLineOrder
    @OrderNumber varchar(30),
    @CustomerCode varchar(30),
    @ProductCode varchar(30),
    @Quantity int,
    @UnitPrice decimal(12,4),
    @OrderedAt datetime2(0)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE
        @CustomerId int,
        @ProductId int,
        @SalesOrderId int,
        @SalesOrderLineId int,
        @OrderStatusId int,
        @StartedTransaction bit = 0;

    IF @OrderNumber IS NULL OR @CustomerCode IS NULL
       OR @ProductCode IS NULL OR @OrderedAt IS NULL
       OR @Quantity IS NULL OR @Quantity <= 0
       OR @UnitPrice IS NULL OR @UnitPrice <= 0
        THROW 50001, 'Invalid input values.', 1;

    IF XACT_STATE() = -1
        THROW 50002, 'The caller transaction is doomed.', 1;

    SELECT @CustomerId = CustomerId
    FROM dbo.Customer
    WHERE CustomerCode = @CustomerCode;

    SELECT @ProductId = ProductId
    FROM dbo.Product
    WHERE ProductCode = @ProductCode AND
          IsActive = 1;

    SELECT @OrderStatusId = OrderStatusId
    FROM dbo.OrderStatus
    WHERE StatusName = 'Accepted';

    IF @CustomerId IS NULL
        THROW 50003, 'Customer not found.', 1;

    IF @ProductId IS NULL
        THROW 50004, 'Active product not found.', 1;

    IF @OrderStatusId IS NULL
        THROW 50005, 'Accepted order status not found.', 1;

    BEGIN TRY
        IF @@TRANCOUNT = 0
        BEGIN
            BEGIN TRANSACTION;
            SET @StartedTransaction = 1;
        END
        ELSE
            SAVE TRANSACTION CreateOrderSave;

        INSERT dbo.SalesOrder(OrderNumber, OrderedAt, OrderStatusId)
        VALUES(@OrderNumber, @OrderedAt, @OrderStatusId);

        SET @SalesOrderId = CONVERT(int, SCOPE_IDENTITY());

        INSERT dbo.SalesOrderLine
            (SourceLineCode, SourceRecordedAt, Quantity, UnitPrice)
        VALUES
            (CONCAT('O-', CONVERT(varchar(36), NEWID())),
             @OrderedAt, @Quantity, @UnitPrice);

        SET @SalesOrderLineId = CONVERT(int, SCOPE_IDENTITY());

        INSERT rel.CustomerSalesOrder(CustomerId, SalesOrderId)
        VALUES(@CustomerId, @SalesOrderId);

        INSERT rel.SalesOrderSalesOrderLine(SalesOrderId, SalesOrderLineId)
        VALUES(@SalesOrderId, @SalesOrderLineId);

        INSERT rel.ProductSalesOrderLine(ProductId, SalesOrderLineId)
        VALUES(@ProductId, @SalesOrderLineId);

        IF @StartedTransaction = 1
            COMMIT TRANSACTION;

        SELECT @SalesOrderId AS SalesOrderId, @SalesOrderLineId AS SalesOrderLineId;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0
        BEGIN
            IF @StartedTransaction = 1
                ROLLBACK TRANSACTION;
            ELSE IF XACT_STATE() = 1
                ROLLBACK TRANSACTION CreateOrderSave;
        END;

        THROW;
    END CATCH;
END;
GO

-- Sanity check
EXEC student.usp_CreateSingleLineOrder
    @OrderNumber = 'STUDENT-ORDER-01',
    @CustomerCode = '17850',
    @ProductCode = '85123A',
    @Quantity = 2,
    @UnitPrice = 5.0000,
    @OrderedAt = '2011-07-31';

SELECT *
FROM reporting.v_SalesDetail
WHERE OrderNumber = 'STUDENT-ORDER-01';
GO
-- -- Find the available order statuses
-- SELECT OrderStatusId, StatusName
-- FROM dbo.OrderStatus
-- ORDER BY OrderStatusId;

-- P2.08 [4; extends P1.06/12] Create student.usp_CheckAvailability
-- (@ProductCode varchar(30),@WarehouseCode varchar(30),@Requested int).
-- Reject unknown codes and nonpositive/NULL quantity. Return ProductCode,
-- WarehouseCode,QuantityOnHand,RequestedQuantity,IsAvailable bit.
-- Unknown position for known product/warehouse means zero; this is not a reservation.
-- Explain why checking and later shipping without locking is a race.

CREATE OR ALTER PROCEDURE student.usp_CheckAvailability
    @ProductCode varchar(30),
    @WarehouseCode varchar(30),
    @Requested int
AS
BEGIN
    SET NOCOUNT ON;

    IF @ProductCode IS NULL OR @WarehouseCode IS NULL
       OR @Requested IS NULL OR @Requested <= 0
        THROW 50010, 'Invalid input values.', 1;

    IF NOT EXISTS
       (SELECT 1 FROM dbo.Product WHERE ProductCode = @ProductCode)
        THROW 50011, 'Unknown product code.', 1;

    IF NOT EXISTS
       (SELECT 1 FROM dbo.Warehouse WHERE WarehouseCode = @WarehouseCode)
        THROW 50012, 'Unknown warehouse code.', 1;

    SELECT
        @ProductCode AS ProductCode,
        @WarehouseCode AS WarehouseCode,
        COALESCE(s.QuantityOnHand, 0) AS QuantityOnHand,
        @Requested AS RequestedQuantity,
        CONVERT(bit,
            CASE WHEN COALESCE(s.QuantityOnHand, 0) >= @Requested
                 THEN 1 ELSE 0 END) AS IsAvailable
    FROM (VALUES (1)) AS v(n)
    LEFT JOIN reporting.v_StockOnHand AS s
      ON s.ProductCode = @ProductCode
     AND s.WarehouseCode = @WarehouseCode;
END;
GO

-- Sanity check
EXEC student.usp_CheckAvailability
    @ProductCode = '85123A',
    @WarehouseCode = 'MAIN',
    @Requested = 5;
GO

-- P2.09 [4; extends P1.21] Create student.usp_RecordPayment
-- (@Reference varchar(40),@OrderNumber varchar(30),@Amount decimal(16,4),
-- @PaidAt datetime2(0)). Atomically insert Payment + allocation with Bank transfer.
-- Serialize payment attempts by locking the target SalesOrder UPDLOCK,HOLDLOCK.
-- Reject unknown orders, invalid/NULL values, and overpayment. Re-throw all failures.
-- Procedure owns its transaction: reject ambient transactions explicitly.

CREATE OR ALTER PROCEDURE student.usp_RecordPayment
    @Reference varchar(40),
    @OrderNumber varchar(30),
    @Amount decimal(16,4),
    @PaidAt datetime2(0)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE
        @SalesOrderId int,
        @PaymentMethodId int,
        @Balance decimal(19,4),
        @PaymentId int;

    IF @@TRANCOUNT <> 0
        THROW 50020, 'This procedure does not accept an ambient transaction.', 1;

    IF @Reference IS NULL OR @OrderNumber IS NULL
       OR @Amount IS NULL OR @Amount <= 0 OR @PaidAt IS NULL
        THROW 50021, 'Invalid payment values.', 1;

    BEGIN TRY
        BEGIN TRANSACTION;

        SELECT @SalesOrderId = SalesOrderId
        FROM dbo.SalesOrder WITH (UPDLOCK, HOLDLOCK)
        WHERE OrderNumber = @OrderNumber;

        IF @SalesOrderId IS NULL
            THROW 50022, 'Order not found.', 1;

        SELECT @Balance = Balance
        FROM reporting.v_OrderBalance
        WHERE OrderNumber = @OrderNumber;

        IF @Balance IS NULL OR @Amount > @Balance
            THROW 50023, 'Payment exceeds the outstanding balance.', 1;

        SELECT @PaymentMethodId = PaymentMethodId
        FROM dbo.PaymentMethod
        WHERE MethodName = 'Bank transfer';

        IF @PaymentMethodId IS NULL
            THROW 50024, 'Bank transfer method not found.', 1;

        INSERT dbo.Payment
            (PaymentReference, PaidAt, Amount, PaymentMethodId)
        VALUES
            (@Reference, @PaidAt, @Amount, @PaymentMethodId);

        SET @PaymentId = CONVERT(int, SCOPE_IDENTITY());

        INSERT rel.PaymentSalesOrder(PaymentId, SalesOrderId, AllocatedAmount)
        VALUES(@PaymentId, @SalesOrderId, @Amount);

        COMMIT TRANSACTION;

        SELECT @PaymentId AS PaymentId;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0
            ROLLBACK TRANSACTION;

        THROW;
    END CATCH;
END;
GO

-- Sanity check
SELECT OrderNumber, TotalAmount, PaidAmount, RefundAmount, Balance
FROM reporting.v_OrderBalance
WHERE OrderNumber = '536365';

-- P2.10 [4; extends P1.10] Test two concurrent payment sessions on a newly
-- created $10 order: session A pays $7 and session B attempts $7. Provide a
-- runnable two-session script and prove at most one succeeds and balance is $3.
-- Keep this test database disposable; do not reset another student's container.

/*
GUIDE D - temporal lookup with APPLY:
SELECT p.ProductCode,x.UnitPrice
FROM dbo.Product p
OUTER APPLY
(
 SELECT TOP(1) h.UnitPrice
 FROM rel.ProductProductPrice r JOIN dbo.ProductPrice h ON h.ProductPriceId=r.ProductPriceId
 WHERE r.ProductId=p.ProductId AND h.EffectiveFrom<'2010-12-02'
 ORDER BY h.EffectiveFrom DESC,h.ProductPriceId DESC
) x;
https://learn.microsoft.com/en-us/sql/t-sql/queries/from-transact-sql
https://learn.microsoft.com/en-us/sql/t-sql/functions/row-number-transact-sql
*/

DECLARE @OrderNumber varchar(30);
DECLARE @CustomerCode varchar(30);
DECLARE @ProductCode varchar(30);
DECLARE @OrderedAt datetime2(0);

SET @OrderedAt = SYSDATETIME();

-- Generate a unique order number
SET @OrderNumber =
    CONCAT('P210-', LEFT(REPLACE(CONVERT(varchar(36), NEWID()), '-', ''), 24));

-- Select an existing customer
SELECT TOP (1) @CustomerCode = CustomerCode
FROM dbo.Customer
ORDER BY CustomerCode;

-- Select an active product
SELECT TOP (1) @ProductCode = ProductCode
FROM dbo.Product
WHERE IsActive = 1
ORDER BY ProductCode;

-- Create a $10 order (quantity 1 x unit price $10)
EXEC student.usp_CreateSingleLineOrder
    @OrderNumber = @OrderNumber,
    @CustomerCode = @CustomerCode,
    @ProductCode = @ProductCode,
    @Quantity = 1,
    @UnitPrice = 10.0000,
    @OrderedAt = @OrderedAt;

-- Display the order number so you can copy it
SELECT @OrderNumber AS OrderNumberToCopy;

-- Verify the initial order balance
SELECT OrderNumber, TotalAmount, PaidAmount, RefundAmount, Balance
FROM reporting.v_OrderBalance
WHERE OrderNumber = @OrderNumber;



-- -- Session A: First payment
-- Start both sessions close together
WAITFOR DELAY '00:00:05';

DECLARE @PaymentReference varchar(40) =
    CONCAT('P210-A-', LEFT(REPLACE(CONVERT(varchar(36), NEWID()), '-', ''), 30));

BEGIN TRY

    EXEC student.usp_RecordPayment
        @Reference = @PaymentReference,
        @OrderNumber = 'P210-0AE3095148AC498F97E4858D',
        @Amount = 7.0000,
        @PaidAt = '2011-07-31';

    PRINT 'Session A: Payment of $7 succeeded.';

END TRY
BEGIN CATCH

    PRINT 'Session A: Payment failed.';
    PRINT ERROR_MESSAGE();

END CATCH;
GO


-- -- Session B: Second payment
-- Start both sessions close together
WAITFOR DELAY '00:00:05';

DECLARE @PaymentReference varchar(40) =
    CONCAT('P210-B-', LEFT(REPLACE(CONVERT(varchar(36), NEWID()), '-', ''), 30));

BEGIN TRY

    EXEC student.usp_RecordPayment
        @Reference = @PaymentReference,
        @OrderNumber = 'P210-0AE3095148AC498F97E4858D',
        @Amount = 7.0000,
        @PaidAt = '2011-07-31';

    PRINT 'Session B: Payment of $7 succeeded.';

END TRY
BEGIN CATCH

    PRINT 'Session B: Payment failed.';
    PRINT ERROR_MESSAGE();

END CATCH;



-- Sanity check
SELECT OrderNumber, TotalAmount, PaidAmount, Balance
FROM reporting.v_OrderBalance
WHERE OrderNumber = 'P210-0AE3095148AC498F97E4858D';

SELECT p.PaymentReference, p.Amount, r.AllocatedAmount
FROM dbo.Payment AS p
INNER JOIN rel.PaymentSalesOrder AS r ON r.PaymentId = p.PaymentId
INNER JOIN dbo.SalesOrder AS so ON so.SalesOrderId = r.SalesOrderId
WHERE so.OrderNumber = 'P210-0AE3095148AC498F97E4858D';
GO

-- P2.11 [4; extends P1.13] Create inline TVF student.ufn_PriceAsOf
-- (@ProductCode varchar(30),@AsOf datetime2(0)) returning ProductCode,UnitPrice,
-- EffectiveFrom. Use TOP(1), <= @AsOf and deterministic identity tie-break.
-- Unknown product or a time before its first price returns no rows.
-- In a rollback transaction add two literal later observations for 85123A:
-- 2011-02-01 at 2.7500 and 2011-06-01 at 2.9500, with their bridges.
-- Demonstrate May selects 2.7500 and July selects 2.9500; prove captured sales
-- line prices did not change, then roll back the added price observations.

CREATE OR ALTER FUNCTION student.ufn_PriceAsOf
(
    @ProductCode varchar(30),
    @AsOf datetime2(0)
)
RETURNS TABLE
AS
RETURN
(
    SELECT p.ProductCode, x.UnitPrice, x.EffectiveFrom
    FROM dbo.Product AS p
    OUTER APPLY
    (
        SELECT TOP (1) pp.ProductPriceId, pp.UnitPrice, pp.EffectiveFrom
        FROM rel.ProductProductPrice AS r
        INNER JOIN dbo.ProductPrice AS pp ON pp.ProductPriceId = r.ProductPriceId
        WHERE r.ProductId = p.ProductId AND
              pp.EffectiveFrom <= @AsOf
        ORDER BY pp.EffectiveFrom DESC, pp.ProductPriceId DESC
    ) AS x
    WHERE p.ProductCode = @ProductCode
      AND @AsOf IS NOT NULL
      AND x.ProductPriceId IS NOT NULL
);
GO

-- Sanity check:
BEGIN TRANSACTION;

DECLARE @ProductId int, @PriceId1 int, @PriceId2 int;

SELECT @ProductId = ProductId
FROM dbo.Product
WHERE ProductCode = '85123A';

INSERT dbo.ProductPrice(PriceCode, EffectiveFrom, UnitPrice)
VALUES('STUDENT-85123A-201102', '2011-02-01', 2.7500);

SET @PriceId1 = CONVERT(int, SCOPE_IDENTITY());

INSERT rel.ProductProductPrice(ProductId, ProductPriceId)
VALUES(@ProductId, @PriceId1);

INSERT dbo.ProductPrice(PriceCode, EffectiveFrom, UnitPrice)
VALUES('STUDENT-85123A-201106', '2011-06-01', 2.9500);

SET @PriceId2 = CONVERT(int, SCOPE_IDENTITY());

INSERT rel.ProductProductPrice(ProductId, ProductPriceId)
VALUES(@ProductId, @PriceId2);

SELECT * FROM student.ufn_PriceAsOf('85123A', '2011-05-01');
SELECT * FROM student.ufn_PriceAsOf('85123A', '2011-07-01');

ROLLBACK TRANSACTION;
GO

-- P2.12 [4; extends P1.11/22] Create student.v_Fulfillment with SourceLineCode,
-- OrderedQuantity,ShippedQuantity,ReturnedQuantity,RemainingQuantity.
-- Include ALL sales lines and aggregate shipments and returns independently.
-- Returned units do not increase the original order's remaining shipment quantity.

CREATE OR ALTER VIEW student.v_Fulfillment
AS
WITH Shipped AS
(
    SELECT r.SalesOrderLineId, SUM(sl.Quantity) AS ShippedQuantity
    FROM rel.SalesOrderLineShipmentLine AS r
    INNER JOIN dbo.ShipmentLine AS sl ON sl.ShipmentLineId = r.ShipmentLineId
    GROUP BY r.SalesOrderLineId
),
Returned AS
(
    SELECT ols.SalesOrderLineId, SUM(srl.Quantity) AS ReturnedQuantity
    FROM rel.SalesOrderLineShipmentLine AS ols
    INNER JOIN rel.ShipmentLineSalesReturnLine AS rs ON rs.ShipmentLineId = ols.ShipmentLineId
    INNER JOIN dbo.SalesReturnLine AS srl ON srl.SalesReturnLineId = rs.SalesReturnLineId
    GROUP BY ols.SalesOrderLineId
)
SELECT sol.SourceLineCode, sol.Quantity AS OrderedQuantity,
       COALESCE(s.ShippedQuantity, 0) AS ShippedQuantity,
       COALESCE(r.ReturnedQuantity, 0) AS ReturnedQuantity,
       sol.Quantity - COALESCE(s.ShippedQuantity, 0) AS RemainingQuantity
FROM dbo.SalesOrderLine AS sol
LEFT JOIN Shipped AS s ON s.SalesOrderLineId = sol.SalesOrderLineId
LEFT JOIN Returned AS r ON r.SalesOrderLineId = sol.SalesOrderLineId;
GO

-- Sanity check
SELECT *
FROM student.v_Fulfillment
WHERE ShippedQuantity > 0
ORDER BY SourceLineCode;

-- P2.13 [4; extends P1.14/17] Compare inline arithmetic, scalar ufn_LineNet and
-- inline TVF reporting over the same source lines. Prove equal totals; capture
-- plans/IO/TIME and scalar-function inlining metadata. Do not assert that every
-- scalar function is always slower: SQL Server may inline eligible functions.

WITH DirectCalculation AS
(
    SELECT ProductCode, OrderNumber, Quantity, UnitPrice, DiscountAmount,
           Quantity * UnitPrice - DiscountAmount AS DirectNet
    FROM reporting.v_SalesDetail
),
ScalarCalculation AS
(
    SELECT ProductCode, OrderNumber,
       student.ufn_LineNet
        (
            Quantity,
            UnitPrice,
            DiscountAmount
        ) AS ScalarNet
    FROM reporting.v_SalesDetail
),
TVFCalculation AS
(
    SELECT
        d.ProductCode,
        d.OrderNumber,
        f.LineAmount AS TVFNet
    FROM DirectCalculation AS d
    CROSS APPLY student.ufn_ProductSales(d.ProductCode) AS f
    WHERE f.OrderNumber = d.OrderNumber
)
SELECT
    SUM(d.DirectNet) AS DirectTotal,
    SUM(s.ScalarNet) AS ScalarTotal,
    SUM(t.TVFNet) AS TVFTotal
FROM DirectCalculation AS d
INNER JOIN ScalarCalculation AS s ON s.ProductCode = d.ProductCode AND
           s.OrderNumber = d.OrderNumber
INNER JOIN TVFCalculation AS t ON t.ProductCode = d.ProductCode AND
           t.OrderNumber = d.OrderNumber;

-- Sanity check
SELECT SUM(LineAmount) AS ViewTotal
FROM reporting.v_SalesDetail;

-- P2.14 [4; extends P1.15/17] Create student.usp_MonthlyProductSales_Fast
-- (@Year int,@Month int) with the SAME contract as the slow version:
-- ProductCode,Units int,SalesAmount decimal(38,4), ordered ProductCode.
-- Validate NULL/ranges; use a half-open date predicate and a justified covering index.
-- Inspect lab.ufn_ProductMonthAmount: INLINE=OFF intentionally preserves the
-- redundant per-product work in the teaching baseline. The fast report should
-- aggregate once rather than invoke that helper.

CREATE INDEX IX_Student_SalesOrder_OrderedAt
ON dbo.SalesOrder(OrderedAt);
GO


CREATE OR ALTER PROCEDURE student.usp_MonthlyProductSales_Fast
    @Year int,
    @Month int
AS
BEGIN
    SET NOCOUNT ON;

    IF @Year IS NULL OR @Year NOT BETWEEN 1 AND 9998
       OR @Month IS NULL OR @Month NOT BETWEEN 1 AND 12
        THROW 50030, 'Invalid year or month.', 1;

    DECLARE @StartDate datetime2(0) =
        DATETIMEFROMPARTS(@Year, @Month, 1, 0, 0, 0, 0);

    DECLARE @EndDate datetime2(0) =
        DATEADD(MONTH, 1, @StartDate);

    SELECT
        sd.ProductCode,
        SUM(sd.Quantity) AS Units,
        SUM(sd.LineAmount) AS SalesAmount
    FROM reporting.v_SalesDetail AS sd
    WHERE sd.OrderedAt >= @StartDate
      AND sd.OrderedAt < @EndDate
    GROUP BY sd.ProductCode
    ORDER BY sd.ProductCode;
END;
GO

-- Sanity checks
EXEC student.usp_MonthlyProductSales_Fast
    @Year = 2011,
    @Month = 7;

EXEC lab.usp_MonthlyProductSales_Slow
    @Year = 2011,
    @Month = 7;

EXEC student.usp_MonthlyProductSales_Fast
    @Year = 2025,
    @Month = 1;
GO

-- P2.15 [4; extends P1.05/17] Create student.usp_CustomerOrderSummary_Fast
-- (@From datetime2(0),@Until datetime2(0),@FirstCustomerCode varchar(30),
-- @LastCustomerCode varchar(30)). Preserve the slow report's customers with zero
-- activity, order-count semantics, half-open dates, and ordering. Use set-based SQL.
-- Output CustomerCode varchar(30),OrderCount int,SalesAmount decimal(19,4).

CREATE OR ALTER PROCEDURE student.usp_CustomerOrderSummary_Fast
    @From datetime2(0),
    @Until datetime2(0),
    @FirstCustomerCode varchar(30),
    @LastCustomerCode varchar(30)
AS
BEGIN
    SET NOCOUNT ON;

    IF @From IS NULL OR @Until IS NULL
       OR @From >= @Until
       OR @FirstCustomerCode IS NULL
       OR @LastCustomerCode IS NULL
       OR @FirstCustomerCode > @LastCustomerCode
        THROW 50031, 'Invalid date or customer range.', 1;

    SELECT c.CustomerCode,
           COUNT(DISTINCT sd.OrderNumber) AS OrderCount,
           CONVERT(decimal(19,4), COALESCE(SUM(sd.LineAmount), 0)) AS SalesAmount
    FROM dbo.Customer AS c
    LEFT JOIN reporting.v_SalesDetail AS sd ON sd.CustomerCode = c.CustomerCode
     AND sd.OrderedAt >= @From AND sd.OrderedAt < @Until
    WHERE c.CustomerCode >= @FirstCustomerCode AND
          c.CustomerCode <= @LastCustomerCode
    GROUP BY c.CustomerCode
    ORDER BY c.CustomerCode;
END;
GO

-- Sanity checks
EXEC student.usp_CustomerOrderSummary_Fast
    @From = '2011-07-01',
    @Until = '2011-08-01',
    @FirstCustomerCode = '17850',
    @LastCustomerCode = '17850';

EXEC lab.usp_CustomerOrderSummary_Slow
    @From = '2011-07-01',
    @Until = '2011-08-01',
    @FirstCustomerCode = '17850',
    @LastCustomerCode = '17850';

-- P2.16 [4; extends P1.16/17] Capture slow BEFORE indexes and fast AFTER indexes
-- plans for July 2011. Explain reads, scans/seeks, cardinality estimates, residual
-- predicates, key lookups, memory grants, spills if present, and index maintenance cost.
-- Also rerun the slow procedure after indexes to distinguish code from index effects.
-- Use sys.dm_exec_function_stats to investigate work hidden inside the deliberately
-- non-inlined helper, not just the apparent cost of the outer graphical plan.

SET STATISTICS IO ON;
SET STATISTICS TIME ON;

EXEC lab.usp_MonthlyProductSales_Slow
    @Year = 2011, @Month = 7;

EXEC student.usp_MonthlyProductSales_Fast
    @Year = 2011, @Month = 7;

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;


-- To inspect the helper function's inlining setting:
SELECT OBJECT_SCHEMA_NAME(object_id) AS SchemaName,
       OBJECT_NAME(object_id) AS FunctionName, is_inlineable
FROM sys.sql_modules
WHERE object_id = OBJECT_ID('lab.ufn_ProductMonthAmount');


-- To investigate function execution statistics:
SELECT OBJECT_NAME(object_id, database_id) AS FunctionName, execution_count,
       total_worker_time, total_elapsed_time, total_logical_reads
FROM sys.dm_exec_function_stats
WHERE database_id = DB_ID() AND
      object_id = OBJECT_ID('lab.ufn_ProductMonthAmount');

-- P2.17 [4; extends P1.16/17] Query Query Store for both report procedure object IDs,
-- query/plan IDs and aggregated execution metrics. Compare a broad and narrow
-- customer range. Explain parameter sensitivity without forcing an unproven plan.
-- Query Store statistics require interval-aware aggregation; counts are not durations.

-- check whether Query Store is enabled:
SELECT actual_state_desc, query_capture_mode_desc
FROM sys.database_query_store_options;


DECLARE @SlowId int =
    OBJECT_ID('lab.usp_CustomerOrderSummary_Slow');

DECLARE @FastId int =
    OBJECT_ID('student.usp_CustomerOrderSummary_Fast');

SELECT q.object_id, q.query_id, p.plan_id, rs.count_executions, rs.avg_duration,
       rs.avg_cpu_time, rs.avg_logical_io_reads, rs.last_execution_time
FROM sys.query_store_query AS q
INNER JOIN sys.query_store_plan AS p ON p.query_id = q.query_id
INNER JOIN sys.query_store_runtime_stats AS rs ON rs.plan_id = p.plan_id
WHERE q.object_id IN (@SlowId, @FastId)
ORDER BY q.object_id, q.query_id, p.plan_id;

-- P2.18 [4; extends P1.17/24] Run instructor PerformanceChecks or build equivalent
-- duplicate-aware bidirectional output comparisons. Include January, July, an empty
-- month, a boundary timestamp, and zero-activity customers. Report repeatable
-- logical-read changes, not a guaranteed wall-clock speedup.

/*
GUIDE E - inserted/deleted are tables, not scalar variables:
SELECT OBJECT_DEFINITION(OBJECT_ID('dbo.tr_Product_Audit'));
A multirow trigger must SELECT from the entire inserted/deleted rowsets.
https://learn.microsoft.com/en-us/sql/relational-databases/triggers/use-the-inserted-and-deleted-tables
https://learn.microsoft.com/en-us/sql/t-sql/functions/original-login-transact-sql
https://learn.microsoft.com/en-us/sql/t-sql/functions/json-value-transact-sql
*/

CREATE TABLE #Slow
(
    ProductCode varchar(30),
    Units int,
    SalesAmount decimal(38,4)
);

CREATE TABLE #Fast
(
    ProductCode varchar(30),
    Units int,
    SalesAmount decimal(38,4)
);

INSERT #Slow
EXEC lab.usp_MonthlyProductSales_Slow
    @Year = 2011, @Month = 7;

INSERT #Fast
EXEC student.usp_MonthlyProductSales_Fast
    @Year = 2011, @Month = 7;

SELECT 'SlowOnly' AS Difference, *
FROM #Slow
EXCEPT
SELECT 'SlowOnly', *
FROM #Fast;

SELECT 'FastOnly' AS Difference, *
FROM #Fast
EXCEPT
SELECT 'FastOnly', *
FROM #Slow;

DROP TABLE #Slow;
DROP TABLE #Fast;
GO

-- P2.19 [4; extends P1.18] Create dbo.tr_Student_ProductPrice_Audit AFTER UPDATE.
-- Write one audit.AuditEvent per affected price, old/new JSON, ORIGINAL_LOGIN()
-- and USER_NAME(), plus audit.ProductAuditEvent using ProductProductPrice.
-- Test two rows, NULL-safe snapshot interpretation, impersonation, and rollback.
-- Product prices are nonnullable; do not manufacture NULL price values.

CREATE OR ALTER TRIGGER dbo.tr_Student_ProductPrice_Audit
ON dbo.ProductPrice
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE
        @ProductPriceId int,
        @ProductId int,
        @OldValue nvarchar(max),
        @NewValue nvarchar(max),
        @AuditEventId bigint;

    DECLARE PriceCursor CURSOR LOCAL FAST_FORWARD FOR
        SELECT
            i.ProductPriceId,
            r.ProductId,
            (
                SELECT d.PriceCode, d.EffectiveFrom, d.UnitPrice
                FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
            ),
            (
                SELECT i.PriceCode, i.EffectiveFrom, i.UnitPrice
                FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
            )
        FROM inserted AS i
        INNER JOIN deleted AS d ON d.ProductPriceId = i.ProductPriceId
        INNER JOIN rel.ProductProductPrice AS r ON r.ProductPriceId = i.ProductPriceId;

    OPEN PriceCursor;

    FETCH NEXT FROM PriceCursor
    INTO @ProductPriceId, @ProductId, @OldValue, @NewValue;

    WHILE @@FETCH_STATUS = 0
    BEGIN
        INSERT audit.AuditEvent
            (Operation, OriginalLogin, ExecutionUser, OldValue, NewValue)
        VALUES
            ('UPDATE', ORIGINAL_LOGIN(), USER_NAME(),
             @OldValue, @NewValue);

        SET @AuditEventId = CONVERT(bigint, SCOPE_IDENTITY());

        INSERT audit.ProductAuditEvent(ProductId, AuditEventId)
        VALUES(@ProductId, @AuditEventId);

        FETCH NEXT FROM PriceCursor
        INTO @ProductPriceId, @ProductId, @OldValue, @NewValue;
    END;

    CLOSE PriceCursor;
    DEALLOCATE PriceCursor;
END;
GO

-- Sanity check
BEGIN TRANSACTION;

DECLARE @OldPrice decimal(12,4);

SELECT @OldPrice = UnitPrice
FROM dbo.ProductPrice
WHERE PriceCode = 'STUDENT-85123A-201106';

UPDATE dbo.ProductPrice
SET UnitPrice = UnitPrice + 0.1000
WHERE PriceCode = 'STUDENT-85123A-201106';

SELECT TOP (5) ae.AuditEventId, ae.Operation, ae.OriginalLogin,
               ae.ExecutionUser, ae.OldValue, ae.NewValue
FROM audit.AuditEvent AS ae
ORDER BY ae.AuditEventId DESC;

ROLLBACK TRANSACTION;

-- P2.20 [4; extends P1.09/18] Create an AFTER INSERT,UPDATE,DELETE trigger on
-- student.ReviewQueue writing immutable JSON evidence to student.ReviewEvidence
-- (EvidenceId int IDENTITY PK,Operation varchar(10),OldValue nvarchar(max) NULL,
-- NewValue nvarchar(max) NULL). This stores event snapshots, not a live FK to
-- deleted rows. Test three-row insert, two-row update, three-row delete and rollback.
-- Explain why evidence survives logical deletion but the whole transaction can roll back.

-- Create the evidence table:
CREATE TABLE student.ReviewEvidence
(
    EvidenceId int IDENTITY(1,1) PRIMARY KEY,
    Operation varchar(10) NOT NULL,
    OldValue nvarchar(max) NULL,
    NewValue nvarchar(max) NULL
);
GO

-- Create the trigger:
CREATE OR ALTER TRIGGER student.tr_ReviewQueue_Evidence
ON student.ReviewQueue
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    INSERT student.ReviewEvidence(Operation, OldValue, NewValue)
    SELECT
        'INSERT',
        NULL,
        (
            SELECT i.ReviewId, i.ReviewNote
            FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
        )
    FROM inserted AS i
    LEFT JOIN deleted AS d
      ON d.ReviewId = i.ReviewId
    WHERE d.ReviewId IS NULL

    UNION ALL

    SELECT
        'UPDATE',
        (
            SELECT d.ReviewId, d.ReviewNote
            FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
        ),
        (
            SELECT i.ReviewId, i.ReviewNote
            FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
        )
    FROM inserted AS i
    JOIN deleted AS d
      ON d.ReviewId = i.ReviewId

    UNION ALL

    SELECT
        'DELETE',
        (
            SELECT d.ReviewId, d.ReviewNote
            FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
        ),
        NULL
    FROM deleted AS d
    LEFT JOIN inserted AS i
      ON i.ReviewId = d.ReviewId
    WHERE i.ReviewId IS NULL;
END;
GO

-- Sanity check
BEGIN TRANSACTION;

INSERT student.ReviewQueue(ReviewNote)
VALUES
    (N'First review'),
    (N'Second review'),
    (N'Third review');

UPDATE student.ReviewQueue
SET ReviewNote = ReviewNote + N' updated'
WHERE ReviewNote IN
    (N'First review', N'Second review', N'Third review');

DELETE FROM student.ReviewQueue
WHERE ReviewNote LIKE N'%updated';

SELECT Operation, COUNT(*) AS EventCount
FROM student.ReviewEvidence
GROUP BY Operation;

SELECT *
FROM student.ReviewEvidence
ORDER BY EvidenceId;

ROLLBACK TRANSACTION;

-- P2.21 [5; extends P1.19/20] DBA: grant LabApplication EXECUTE on the assessed
-- customer procedure, prove direct base-table SELECT fails yet the same-owner
-- procedure succeeds. Explain ownership chaining versus EXECUTE AS.
-- Show that DENY and role membership are evaluated in the appropriate access path.

-- Confirm that the role exists.
SELECT name
FROM sys.database_principals
WHERE name = 'LabApplication'
  AND type = 'R';

-- Grant execution on the assessed customer procedure.
GRANT EXECUTE
ON OBJECT::student.usp_CustomerOrders
TO LabApplication;

-- Deny direct access to the base table.
DENY SELECT
ON OBJECT::dbo.Customer
TO LabApplication;
GO


SELECT *
FROM dbo.Customer;

EXEC student.usp_CustomerOrders
    @CustomerCode = '17850';

-- P2.22 [5; extends P1.20] DBA: complete AdminSetup's EXECUTE AS LOGIN and
-- certificate-signed DMV demo. Show the original login/current user before,
-- during and after; prove the unsigned direct DMV access fails (error 300)
-- but the signed module succeeds for the restricted application user.
-- Explain signature invalidation after ALTER and re-signing.

-- Before impersonation
SELECT
    ORIGINAL_LOGIN() AS OriginalLogin,
    SUSER_SNAME() AS CurrentLogin,
    USER_NAME() AS CurrentDatabaseUser;
GO

-- Use the real mapped login created by AdminSetup
EXECUTE AS LOGIN = 'PSI2025_LabLogin';

-- During impersonation
SELECT
    ORIGINAL_LOGIN() AS OriginalLogin,
    SUSER_SNAME() AS CurrentLogin,
    USER_NAME() AS CurrentDatabaseUser;
GO

-- Direct DMV access should fail with permission error 300
BEGIN TRY
    EXEC sys.sp_executesql
        N'SELECT COUNT_BIG(*) AS CachedStatementCount
          FROM sys.dm_exec_query_stats;';

    PRINT 'Unexpected: direct DMV access succeeded.';
END TRY
BEGIN CATCH
    SELECT
        ERROR_NUMBER() AS ErrorNumber,
        ERROR_MESSAGE() AS ErrorMessage;

    IF ERROR_NUMBER() <> 300
        THROW;
END CATCH;
GO

-- The certificate-signed procedure should succeed
EXEC student.usp_SignedPlanCount;
GO

-- Restore the original security context
REVERT;
GO

-- After REVERT
SELECT
    ORIGINAL_LOGIN() AS OriginalLogin,
    SUSER_SNAME() AS CurrentLogin,
    USER_NAME() AS CurrentDatabaseUser;
GO

ADD SIGNATURE TO OBJECT::student.usp_SignedPlanCount
BY CERTIFICATE PSI2025_PerformanceCertificate;



SELECT name, type_desc
FROM sys.server_principals
WHERE type IN ('S', 'U')
ORDER BY name;

SELECT name, type_desc
FROM sys.database_principals
WHERE type IN ('S', 'U', 'R')
ORDER BY name;

SELECT name, certificate_id, subject, start_date, expiry_date, 
       pvt_key_encryption_type_desc
FROM sys.certificates;

-- Sanity check
SELECT ORIGINAL_LOGIN() AS OriginalLogin, SUSER_SNAME() AS CurrentLogin,
       USER_NAME() AS CurrentDatabaseUser;

-- P2.23 [5; extends P1.18/19] Container administrator + DBA: provision the audit
-- directory as documented, enable AdminSetup's audit section, perform a permitted
-- audited access and a denied UPDATE on dbo.Product, then query fn_get_audit_file.
-- Submit event action, success flag and principal evidence. Explain failed writes
-- versus committed DML trigger events, audit-file privileges and container persistence.

-- Permitted SELECT as LabAnalyst
EXECUTE AS USER = 'LabAnalyst';

SELECT TOP (1) ProductCode
FROM dbo.Product
ORDER BY ProductCode;

REVERT;
GO

-- Denied UPDATE as LabWarehouse
EXECUTE AS USER = 'LabWarehouse';

BEGIN TRY
    UPDATE dbo.Product
    SET IsActive = 0
    WHERE ProductCode = '71053';
END TRY
BEGIN CATCH
    SELECT
        ERROR_NUMBER() AS ExpectedPermissionError,
        ERROR_MESSAGE() AS ErrorMessage;
END CATCH;

REVERT;
GO



WAITFOR DELAY '00:00:02';
GO



SELECT event_time, action_id, succeeded, session_server_principal_name, 
       server_principal_name, database_principal_name, statement
FROM sys.fn_get_audit_file(
    N'/var/opt/mssql/audit-ProductSalesInventory/*.sqlaudit',
    DEFAULT,
    DEFAULT
)
WHERE database_name = N'ProductSalesInventory'
ORDER BY event_time DESC;
GO



SELECT name, is_state_enabled, type_desc
FROM sys.server_audits;

SELECT name, is_state_enabled
FROM sys.database_audit_specifications;

SELECT event_time, action_id, succeeded, session_server_principal_name,
    server_principal_name, database_principal_name, statement
FROM sys.fn_get_audit_file
(
    N'/var/opt/mssql/audit-ProductSalesInventory/*.sqlaudit',
    DEFAULT,
    DEFAULT
)
ORDER BY event_time;

-- P2.24 [5; extends P1.24] Deliver a final reporting/administration packet:
-- optimized reports with unchanged contracts; v_Fulfillment; monthly sales and
-- running stock; both business investigations; least-privilege evidence; audit
-- evidence; and a reconciliation summary. Run automated checks from a fresh
-- baseline plus solutions and explain each documented small-table exception.
/*
GUIDE F - discover unfamiliar administration and performance features:
Query Store catalog example:
SELECT actual_state_desc,query_capture_mode_desc FROM sys.database_query_store_options;
Read the procedure-query-plan-runtime-statistics relationships before joining them.
https://learn.microsoft.com/en-us/sql/relational-databases/performance/monitoring-performance-by-using-the-query-store
https://learn.microsoft.com/en-us/sql/relational-databases/system-catalog-views/sys-query-store-runtime-stats-transact-sql
https://learn.microsoft.com/en-us/sql/relational-databases/user-defined-functions/scalar-udf-inlining
https://learn.microsoft.com/en-us/sql/relational-databases/system-dynamic-management-views/sys-dm-exec-function-stats-transact-sql
https://learn.microsoft.com/en-us/sql/t-sql/language-elements/save-transaction-transact-sql
https://learn.microsoft.com/en-us/sql/t-sql/queries/hints-transact-sql-table
https://learn.microsoft.com/en-us/sql/relational-databases/tutorial-signing-stored-procedures-with-a-certificate
https://learn.microsoft.com/en-us/sql/relational-databases/security/auditing/sql-server-audit-database-engine
https://learn.microsoft.com/en-us/sql/t-sql/functions/datefromparts-transact-sql
https://learn.microsoft.com/en-us/sql/t-sql/functions/datediff-transact-sql
https://learn.microsoft.com/en-us/sql/t-sql/language-elements/case-transact-sql
https://learn.microsoft.com/en-us/sql/relational-databases/json/format-query-results-as-json-with-for-json-sql-server
Use AdminSetup's signed cached-statement-count procedure as the security guide,
not a blanket permission grant on server DMVs. Server-scope demonstrations use
EXECUTE AS LOGIN with a real mapped login; WITHOUT LOGIN users are database-scoped.
*/

-- Monthly product sales
EXEC student.usp_MonthlyProductSales_Fast
    @Year = 2011,
    @Month = 7;


-- Running stock for product 85123A at MAIN
SELECT sm.OccurredAt, sm.MovementCode, sm.QuantityChange,
       SUM(sm.QuantityChange) OVER
    (
        ORDER BY sm.OccurredAt, sm.StockMovementId
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS RunningQuantity
FROM dbo.StockMovement AS sm
INNER JOIN rel.ProductStockMovement AS psm ON psm.StockMovementId = sm.StockMovementId
INNER JOIN dbo.Product AS p ON p.ProductId = psm.ProductId
INNER JOIN rel.WarehouseStockMovement AS wsm ON wsm.StockMovementId = sm.StockMovementId
INNER JOIN dbo.Warehouse AS w ON w.WarehouseId = wsm.WarehouseId
WHERE p.ProductCode = '85123A' AND
      w.WarehouseCode = 'MAIN'
ORDER BY sm.OccurredAt, sm.StockMovementId;

-- Fulfillment report
SELECT *
FROM student.v_Fulfillment
ORDER BY SourceLineCode;

-- Business investigations
SELECT AnomalyType, BusinessCode, Measure
FROM reporting.v_BusinessAnomalies
ORDER BY AnomalyType, BusinessCode;

-- Customer order summary
EXEC student.usp_CustomerOrderSummary_Fast
    @From = '2011-07-01',
    @Until = '2011-08-01',
    @FirstCustomerCode = '17850',
    @LastCustomerCode = '17850';

-- Order balance reconciliation
SELECT OrderNumber, TotalAmount, PaidAmount, RefundAmount, NetSales, NetReceipts, Balance
FROM reporting.v_OrderBalance
ORDER BY OrderNumber;


-- Sanity check
-- Check that fulfillment includes every sales line.
SELECT
    (SELECT COUNT(*) FROM dbo.SalesOrderLine) AS SalesLineCount,
    (SELECT COUNT(*) FROM student.v_Fulfillment) AS FulfillmentRowCount;

-- Check that the stock report has one row per eligible position.
SELECT
    COUNT(*) AS PositionCount
FROM reporting.v_StockOnHand;

-- Check for negative order balances.
SELECT *
FROM reporting.v_OrderBalance
WHERE Balance < 0;




-- -- final reporting results
-- Order balances
SELECT *
FROM reporting.v_OrderBalance
ORDER BY OrderNumber;

-- Stock on hand
SELECT *
FROM reporting.v_StockOnHand
ORDER BY WarehouseCode, ProductCode;

-- Business anomalies
SELECT *
FROM reporting.v_BusinessAnomalies
ORDER BY AnomalyType, BusinessCode;

-- Fulfillment
SELECT *
FROM student.v_Fulfillment
ORDER BY SourceLineCode;