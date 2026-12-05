
-- -- Lecture Nov 18, 2026

-- -- Important tip for rerun the database: 
-- -- Run "AdminCleanup", "Reset", "Setup", "AdminSetup" in order.
-- -- before running turn on the SQLCMD mode when there is : or ; at the begining.

/*
PRODUCT SALES AND INVENTORY - PART 1: FOUNDATIONS
SQL Server 2025 / VS Code MSSQL extension. 24 tasks, 100 points.
Read ProductSalesInventory_Background.md and the ERD first.
Begin with a fresh baseline. Save your answers in a copy of this file.
Run DDL as your local database administrator. Role tests explicitly change context.
Return the requested column names and order; sort only where specified.
Money is decimal, never FLOAT. Date intervals are [start, end).
For mutations: show before/after, then ROLLBACK unless explicitly told otherwise.
Supply SQL, result evidence, and a short explanation for EVERY task.
Examples are guides: select and execute the SQL inside the example comment.
Do not install instructor solutions before attempting the assignment.
*/
USE ProductSalesInventory;
GO

/*
GUIDE A - following a bridge (a different business relationship):
SELECT s.SupplierName, p.PurchaseOrderNumber
FROM dbo.Supplier s
JOIN rel.SupplierPurchaseOrder r ON r.SupplierId=s.SupplierId
JOIN dbo.PurchaseOrder p ON p.PurchaseOrderId=r.PurchaseOrderId
ORDER BY p.PurchaseOrderNumber;
Discover JOIN and GROUP BY:
https://learn.microsoft.com/en-us/sql/t-sql/queries/from-transact-sql
https://learn.microsoft.com/en-us/sql/t-sql/queries/select-group-by-transact-sql
*/
-- P1.01 [4] Schema discovery. Return TableSchema, TableName, PrimaryKeyColumn,
-- IsIdentity for entity tables. Explain why keys do not encode product information.

SELECT s.name, object_Name(c.object_id), c.name, c.is_identity, k.type
-- SELECT c.* , k.*, object_Name(k.object_id), t.* 
FROM sys.columns c  
    INNER JOIN sys.tables t on c.object_id = t.object_id
    INNER JOIN sys.schemas s on t.schema_id = s.schema_id
    INNER JOIN sys.key_constraints k on k.parent_object_id = t.object_id
WHERE s.name = 'dbo' AND
      k.type = 'PK'
    --   k.type != 'PK'


-- -- views in system table:
-- SELECT * FROM sys.tables
-- SELECT * FROM sys.columns
-- SELECT object_id FROM sys.columns
-- SELECT object_Name(object_id) FROM sys.columns

-- P1.02 [4] Return ProductCode, ProductName for active products containing LANTERN,
-- sorted by ProductCode. Use a predicate, not a hardcoded list of codes.

-- -- Hadi
SELECT ProductCode, ProductName, IsActive
FROM dbo.Product
WHERE IsActive = 1 AND
      ProductName LIKE '%LANTERN%'
ORDER BY ProductCode;

-- P1.03 [4] Follow customer/order/line/product bridges. For order 536365 return
-- OrderNumber, CustomerCode, ProductCode, Quantity, UnitPrice, DiscountAmount,
-- LineAmount. Sort by ProductCode. Do not select a prebuilt reporting view.

-- -- Hadi
SELECT so.OrderNumber, c.CustomerCode, p.ProductCode, sol.Quantity, sol.UnitPrice, sol.DiscountAmount, 
       sol.Quantity * sol.UnitPrice - sol.DiscountAmount AS LineAmount
FROM dbo.Customer c
    INNER JOIN rel.CustomerSalesOrder cso ON cso.CustomerId = c.CustomerId
    INNER JOIN dbo.SalesOrder so ON so.SalesOrderId = cso.SalesOrderId
    INNER JOIN rel.SalesOrderSalesOrderLine sosol ON sosol.SalesOrderId = so.SalesOrderId
    INNER JOIN dbo.SalesOrderLine sol ON sol.SalesOrderLineId = sosol.SalesOrderLineId
    INNER JOIN rel.ProductSalesOrderLine psol ON psol.SalesOrderLineId = sol.SalesOrderLineId
    INNER JOIN dbo.Product p ON p.ProductId = psol.ProductId
WHERE so.OrderNumber = '536365'
ORDER BY p.ProductCode;

-- Sanity check
SELECT *
FROM reporting.v_SalesDetail
WHERE OrderNumber = '536365'
ORDER BY ProductCode;


-- SELECT so.OrderNumber, c.CustomerCode, p.ProductCode, sol.Quantity, sol.UnitPrice, sol.DiscountAmount,
--        sol.Quantity * sol.UnitPrice - sol.DiscountAmount AS LineAmount
-- FROM dbo.SalesOrder AS so
-- INNER JOIN rel.CustomerSalesOrder AS cso ON so.SalesOrderId = cso.SalesOrderId
-- INNER JOIN dbo.Customer AS c ON cso.CustomerId = c.CustomerId
-- INNER JOIN rel.SalesOrderSalesOrderLine AS sosol ON so.SalesOrderId = sosol.SalesOrderId
-- INNER JOIN dbo.SalesOrderLine AS sol ON sosol.SalesOrderLineId = sol.SalesOrderLineId
-- INNER JOIN rel.ProductSalesOrderLine AS psol ON sol.SalesOrderLineId = psol.SalesOrderLineId
-- INNER JOIN dbo.Product AS p ON psol.ProductId = p.ProductId
-- WHERE so.OrderNumber = '536365'
-- ORDER BY p.ProductCode;


-- P1.04 [4] Using reporting.v_SalesDetail, return ReportYear, ReportMonth,
-- Units, SalesAmount, grouped by calendar year/month, ordered chronologically.
-- Units is the sum of Quantity; SalesAmount is the sum of LineAmount.

SELECT DATEPART(YEAR,OrderedAt) AS ReportYear,
       DATEPART(MONTH,OrderedAt) AS ReportMonth,
       --CONCAT(DATEPART(YEAR,OrderedAt),'-',DATEPART(MONTH,OrderedAt)),
       SUM(Quantity) AS Units,
       SUM(LineAmount) AS SalesAmount
FROM reporting.v_SalesDetail
GROUP BY CONCAT(DATEPART(YEAR,OrderedAt),'-',DATEPART(MONTH,OrderedAt)),
         DATEPART(YEAR,OrderedAt),
         DATEPART(MONTH,OrderedAt)
ORDER BY ReportYear, ReportMonth

-- SELECT * FROM reporting.v_SalesDetail
-- SELECT OrderedAt FROM reporting.v_SalesDetail

-- P1.05 [4] LEFT JOIN customers to CustomerSalesOrder. Return CustomerCode,
-- OrderCount for ALL customers, including zero matches; sort by CustomerCode.
-- Explain COUNT(*) versus COUNT(SalesOrderId).

-- -- Hadi
SELECT c.CustomerCode, COUNT(cso.SalesOrderId) AS OrderCount
FROM dbo.Customer c
    LEFT JOIN rel.CustomerSalesOrder cso ON cso.CustomerId = c.CustomerId
GROUP BY c.CustomerCode
ORDER BY c.CustomerCode;

-- Sanity check
SELECT CustomerCode
FROM dbo.Customer
WHERE CustomerId NOT IN
(
    SELECT CustomerId
    FROM rel.CustomerSalesOrder
);

-- P1.06 [4] Read reporting.v_StockOnHand. Return WarehouseCode, ProductCode,
-- QuantityOnHand for MAIN, sorted by ProductCode. Explain the ledger's signs.

-- SELECT *
SELECT WarehouseCode, QuantityOnHand
FROM reporting.v_StockOnHand
WHERE ProductCode = '22900'

/*
GUIDE B - reversible mutation:
SET XACT_ABORT ON;
BEGIN TRANSACTION;
INSERT dbo.Product(ProductCode,ProductName) VALUES('EXAMPLE-SAMPLE',N'Display sample');
SELECT ProductCode,ProductName FROM dbo.Product WHERE ProductCode='EXAMPLE-SAMPLE';
ROLLBACK;
SELECT ProductCode FROM dbo.Product WHERE ProductCode='EXAMPLE-SAMPLE';
Discover SCOPE_IDENTITY, transactions, INSERT/UPDATE/DELETE:
https://learn.microsoft.com/en-us/sql/t-sql/functions/scope-identity-transact-sql
https://learn.microsoft.com/en-us/sql/t-sql/language-elements/transactions-transact-sql
https://learn.microsoft.com/en-us/sql/t-sql/statements/insert-transact-sql
https://learn.microsoft.com/en-us/sql/t-sql/queries/update-transact-sql
https://learn.microsoft.com/en-us/sql/t-sql/statements/delete-transact-sql
*/
-- P1.07 [4] In one transaction insert product STUDENT-MUG, one ProductPrice
-- effective 2011-07-01 at 4.5000, and its separate bridge. Capture identities,
-- prove all three rows join, then roll back. Never assume an identity value.

-- -- Hadi
SET XACT_ABORT ON;

BEGIN TRANSACTION;

DECLARE @ProductId INT;
DECLARE @ProductPriceId INT;

-- Insert product
INSERT INTO dbo.Product(ProductCode, ProductName)
VALUES ('STUDENT-MUG', N'Student Mug');

SET @ProductId = CONVERT(INT, SCOPE_IDENTITY());

-- Insert product price
INSERT INTO dbo.ProductPrice
    (PriceCode, EffectiveFrom, UnitPrice)
VALUES
    ('STUDENT-MUG-PRICE', '2011-07-01', 4.5000);

SET @ProductPriceId = CONVERT(INT, SCOPE_IDENTITY());

-- Insert bridge relationship
INSERT INTO rel.ProductProductPrice
    (ProductId, ProductPriceId)
VALUES
    (@ProductId, @ProductPriceId);

-- Prove all three records are connected
SELECT p.ProductId, p.ProductCode, p.ProductName, pp.ProductPriceId, pp.PriceCode,
       pp.EffectiveFrom, pp.UnitPrice
FROM dbo.Product p
    INNER JOIN rel.ProductProductPrice r ON r.ProductId = p.ProductId
    INNER JOIN dbo.ProductPrice pp ON pp.ProductPriceId = r.ProductPriceId
WHERE p.ProductId = @ProductId;

-- Roll back all three inserts
ROLLBACK TRANSACTION;

-- Prove product did not survive
SELECT *
FROM dbo.Product
WHERE ProductCode = 'STUDENT-MUG';

-- P1.08 [4] Soft-deactivate product 71053. Show before/after and rollback.
-- Explain why deleting a product with historical relationships is not appropriate.

-- -- Hadi
BEGIN TRANSACTION;

-- Before
SELECT ProductCode, ProductName, IsActive
FROM dbo.Product
WHERE ProductCode = '71053';

-- Update
UPDATE dbo.Product
SET IsActive = 0
WHERE ProductCode = '71053';

-- After
SELECT ProductCode, ProductName, IsActive
FROM dbo.Product
WHERE ProductCode = '71053';

ROLLBACK TRANSACTION;

-- Verify rollback
SELECT ProductCode, ProductName, IsActive
FROM dbo.Product
WHERE ProductCode = '71053';

-- P1.09 [4] Create student.ReviewQueue(ReviewId int IDENTITY primary key,
-- ReviewNote nvarchar(120) NOT NULL). In a transaction insert three distinct
-- review notes; DELETE one by captured identity and prove two remain; rollback.
-- Keep the empty demonstration table for Part 2.

CREATE TABLE student.ReviewQueue
(
ReviewId int IDENTITY primary key,
ReviewNote nvarchar(120) NOT NULL    
)

BEGIN TRANSACTION
INSERT INTO student.ReviewQueue(ReviewNote) VALUES ('Note 1');
INSERT INTO student.ReviewQueue(ReviewNote) VALUES ('Note 2');
INSERT INTO student.ReviewQueue(ReviewNote) VALUES ('Note 3');

SELECT * FROM student.ReviewQueue

DECLARE @ReviewId INT
SET @ReviewId = (select CONVERT(INT, SCOPE_IDENTITY()))

DELETE FROM student.ReviewQueue

SELECT * FROM student.ReviewQueue

SELECT @@TRANCOUNT

ROLLBACK

SELECT @@TRANCOUNT

-- P1.10 [4] In a disposable transaction try a negative SalesOrderLine quantity.
-- Include SourceLineCode and SourceRecordedAt. Capture the expected CHECK
-- error (547), rollback safely, prove no row survived, and show @@TRANCOUNT=0.
/*
Guided constraint-test pattern (new control-flow syntax is explained further in Part 2):
BEGIN TRY
 BEGIN TRANSACTION;
 INSERT dbo.Supplier(SupplierCode,SupplierName,LeadTimeDays) VALUES('BAD-EXAMPLE',N'Test',-1);
 ROLLBACK; -- reached only if the expected constraint did not reject the row
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK;
 IF ERROR_NUMBER()<>547 THROW;
 SELECT ERROR_NUMBER() AS ExpectedCheckError;
END CATCH;
https://learn.microsoft.com/en-us/sql/t-sql/language-elements/try-catch-transact-sql
*/

/*
GUIDE C - a simple reusable view (execute DDL in its own batch):
CREATE OR ALTER VIEW student.v_ExampleSuppliers
AS SELECT SupplierCode,SupplierName FROM dbo.Supplier;
https://learn.microsoft.com/en-us/sql/t-sql/statements/create-view-transact-sql

GUIDE D - parameterized procedure (its own batch):
CREATE OR ALTER PROCEDURE student.usp_ExampleSupplier @SupplierCode varchar(30)
AS
BEGIN
 SET NOCOUNT ON;
 SELECT SupplierCode,SupplierName FROM dbo.Supplier WHERE SupplierCode=@SupplierCode;
END;
Then: EXEC student.usp_ExampleSupplier @SupplierCode='HEARTH';
https://learn.microsoft.com/en-us/sql/t-sql/statements/create-procedure-transact-sql
*/

-- -- Hadi
DECLARE @SourceLineCode VARCHAR(40);
DECLARE @SourceRecordedAt DATETIME2(0);

SET @SourceLineCode =
    CONCAT('NEG-', CONVERT(VARCHAR(36), NEWID()));

SET @SourceRecordedAt = '2026-12-02';

BEGIN TRY

    BEGIN TRANSACTION;

    -- Attempt to insert an invalid negative quantity
    INSERT INTO dbo.SalesOrderLine
        (SourceLineCode, SourceRecordedAt, Quantity, UnitPrice)
    VALUES
        (@SourceLineCode, @SourceRecordedAt, -5, 10.0000);

    -- Reached only if the CHECK constraint does not reject it
    ROLLBACK TRANSACTION;

END TRY
BEGIN CATCH

    IF XACT_STATE() <> 0
        ROLLBACK TRANSACTION;

    IF ERROR_NUMBER() <> 547
        THROW;

    SELECT
        ERROR_NUMBER() AS ExpectedCheckError,
        ERROR_MESSAGE() AS ErrorMessage;

END CATCH;

-- Prove no invalid row survived
SELECT SourceLineCode, SourceRecordedAt, Quantity, UnitPrice
FROM dbo.SalesOrderLine
WHERE SourceLineCode = @SourceLineCode;

-- Check transaction count
SELECT @@TRANCOUNT AS TransactionCount;
GO

-- P1.11 [4] Create student.v_OrderTotals with SalesOrderId, OrderNumber,
-- TotalAmount. Reuse reporting.v_SalesDetail; one row per order with lines.
-- Compare order 536365 with P1.03; do not aggregate a header after payment joins.

-- CREATE OR ALTER VIEW student.v_OrderTotals
-- AS 
--     SELECT so.SalesOrderId, so.OrderNumber, sum(sol.Quantity * sol.UnitPrice) AS TotalAmount
--     FROM SalesOrder so  
--         INNER JOIN rel.SalesOrderSalesOrderLine sosol on sosol.SalesOrderId = so.SalesOrderId
--         INNER JOIN dbo.SalesOrderLine sol on sosol.SalesOrderLineId = sol.SalesOrderLineId
--     GROUP BY so.OrderNumber, so.SalesOrderId;

CREATE OR ALTER VIEW student.v_OrderTotals
AS
    SELECT SalesOrderId, OrderNumber, SUM(LineAmount) AS TotalAmount
    FROM reporting.v_SalesDetail
    GROUP BY OrderNumber, SalesOrderId
GO

SELECT * FROM student.v_OrderTotals
SELECT * FROM reporting.v_SalesDetail
SELECT top 10 * FROM SalesOrder
SELECT top 10 * FROM SalesOrderLine
-- SalesOrderId, OrderNumber, TotalAmount
GO

-- P1.12 [4] Create student.usp_CustomerOrders(@CustomerCode varchar(30)).
-- Reject NULL/unknown codes with THROW. Return OrderNumber, OrderedAt,
-- TotalAmount ordered by OrderedAt, OrderNumber. Demonstrate customer 17850.

/*
GUIDE E - inline TVF (its own batch):
CREATE OR ALTER FUNCTION student.ufn_ExampleSuppliers(@Days int)
RETURNS TABLE AS RETURN
(SELECT SupplierCode,LeadTimeDays FROM dbo.Supplier WHERE LeadTimeDays<=@Days);
Then: SELECT * FROM student.ufn_ExampleSuppliers(7);

Scalar function example (another batch):
CREATE OR ALTER FUNCTION student.ufn_ExampleDouble(@Units int)
RETURNS int AS BEGIN RETURN @Units*2; END;
https://learn.microsoft.com/en-us/sql/t-sql/statements/create-function-transact-sql
*/

-- -- Hadi
CREATE OR ALTER PROCEDURE student.usp_CustomerOrders
    @CustomerCode VARCHAR(30)
AS
BEGIN
    SET NOCOUNT ON;

    IF @CustomerCode IS NULL
       OR NOT EXISTS
       (
           SELECT 1
           FROM dbo.Customer
           WHERE CustomerCode = @CustomerCode
       )
    BEGIN
        THROW 50001, 'Invalid or unknown CustomerCode.', 1;
    END;

    SELECT v.OrderNumber, v.OrderedAt, SUM(v.LineAmount) AS TotalAmount
    FROM reporting.v_SalesDetail v
    WHERE v.CustomerCode = @CustomerCode
    GROUP BY v.OrderNumber, v.OrderedAt
    ORDER BY v.OrderedAt, v.OrderNumber;
END;
GO

-- Sanity check
-- return orders
EXEC student.usp_CustomerOrders
    @CustomerCode = '17850';

-- return the expected error
EXEC student.usp_CustomerOrders
    @CustomerCode = 'INVALID';
GO

-- P1.13 [4] Create inline TVF student.ufn_ProductSales(@ProductCode varchar(30)).
-- Return OrderNumber, OrderedAt, Quantity, LineAmount from reporting.v_SalesDetail.
-- Unknown/NULL product codes yield no rows (a filter, not an error).

CREATE OR ALTER FUNCTION student.ufn_ProductSales(@ProductCode varchar(30))
RETURNS TABLE AS RETURN
(
    SELECT OrderNumber, OrderedAt, Quantity, LineAmount
    FROM reporting.v_SalesDetail
    WHERE ProductCode = @ProductCode
)
GO

SELECT top 10 * 
FROM (SELECT distinct ProductCode FROM reporting.v_SalesDetail) products

-- 10002
-- 10080
-- 10120
-- 10123C
-- 10124A
-- 10124G
-- 10125
-- 10133
-- 10135
-- 11001

SELECT * FROM student.ufn_ProductSales('10123c')
GO
-- P1.14 [4] Create scalar student.ufn_LineNet(@Quantity int,
-- @UnitPrice decimal(12,4),@DiscountAmount decimal(16,4)), returning decimal(19,4).
-- Calculate quantity*price-discount. NULL propagates; invalid negative inputs
-- or discount exceeding gross return NULL (functions cannot THROW).
-- Test valid, NULL, negative, and excessive-discount cases.

CREATE OR ALTER FUNCTION student.ufn_LineNet(@Quantity int, @UnitPrice decimal(12,4),@DiscountAmount decimal(16,4))
RETURNS decimal(19,4)
AS 
BEGIN 
    IF @Quantity is NULL or @UnitPrice is NULL or @DiscountAmount is NULL
    BEGIN
        RETURN NULL
    END

    IF @Quantity <= 0 or @UnitPrice <= 0 or @DiscountAmount < 0
    BEGIN
        RETURN NULL
    END

    DECLARE @grossLineAmount DECIMAL(16,4)
    SET @grossLineAmount = @Quantity * @UnitPrice

    IF @grossLineAmount < @DiscountAmount
    BEGIN
        RETURN NULL
    END

    RETURN ((@Quantity * @UnitPrice) - @DiscountAmount)
    -- quantity*price-discount
END;

-- Test valid, NULL, negative, and excessive-discount cases.
GO

SELECT student.ufn_LineNet(3, 3.5, 1)
SELECT student.ufn_LineNet(null, 3.5, 1)
SELECT student.ufn_LineNet(3, null, 1)
SELECT student.ufn_LineNet(3, 3.5, null)
SELECT student.ufn_LineNet(-3, 3.5, 1)
SELECT student.ufn_LineNet(3, -3.5, 1)
SELECT student.ufn_LineNet(3, 3.5, -1)
SELECT student.ufn_LineNet(3, 3.5, 15)


/*
GUIDE F - inspect an index, not just its existence:
SELECT name,type_desc FROM sys.indexes WHERE object_id=OBJECT_ID('dbo.Supplier');
Example DDL in a separate selected batch:
CREATE INDEX IX_Example_SupplierLeadTime ON dbo.Supplier(LeadTimeDays)
INCLUDE(SupplierName);
https://learn.microsoft.com/en-us/sql/t-sql/statements/create-index-transact-sql
https://learn.microsoft.com/en-us/sql/relational-databases/performance/execution-plans
https://learn.microsoft.com/en-us/sql/t-sql/statements/set-statistics-io-transact-sql
*/
-- P1.15 [4] Create IX_Student_ProductName on Product(ProductName) INCLUDE(ProductCode).
-- Compare plans for prefix 'WHITE%' and contains '%WHITE%'. Explain why the
-- optimizer may choose differently and why an index does not guarantee a seek.

SELECT name,type_desc FROM sys.indexes WHERE object_id=OBJECT_ID('dbo.Product');

CREATE INDEX IX_Student_ProductName ON dbo.Product(ProductName)
INCLUDE(ProductCode);

SELECT * FROM Product WHERE ProductName LIKE 'WITE%'
SELECT * FROM Product WHERE ProductName LIKE '%WITE%'

-- P1.16 [4] Capture estimated and actual plans in VS Code for P1.03.
-- Identify a seek/scan, a join operator, and estimated versus actual row counts.
-- Explain that estimated plans do not execute the query.

-- -- Hadi
-- Use P1.03 query. First, enable the estimated execution plan in VS Code and 
-- execute the query. Then enable the actual execution plan and execute it again.
SELECT so.OrderNumber, c.CustomerCode, p.ProductCode, sol.Quantity, sol.UnitPrice, sol.DiscountAmount, 
       sol.Quantity * sol.UnitPrice - sol.DiscountAmount AS LineAmount
FROM dbo.Customer c
    INNER JOIN rel.CustomerSalesOrder cso ON cso.CustomerId = c.CustomerId
    INNER JOIN dbo.SalesOrder so ON so.SalesOrderId = cso.SalesOrderId
    INNER JOIN rel.SalesOrderSalesOrderLine sosol ON sosol.SalesOrderId = so.SalesOrderId
    INNER JOIN dbo.SalesOrderLine sol ON sol.SalesOrderLineId = sosol.SalesOrderLineId
    INNER JOIN rel.ProductSalesOrderLine psol ON psol.SalesOrderLineId = sol.SalesOrderLineId
    INNER JOIN dbo.Product p ON p.ProductId = psol.ProductId
WHERE so.OrderNumber = '536365'
ORDER BY p.ProductCode;

-- P1.17 [4] Enable STATISTICS IO/TIME, execute
-- lab.usp_MonthlyProductSales_Slow @Year=2011,@Month=7, then disable statistics.
-- Record reads, CPU, elapsed time, actual plan, parameters, and container limits.
-- Do not change the report yet; do not clear shared server caches.

SET STATISTICS IO ON;
SET STATISTICS TIME ON;

EXEC lab.usp_MonthlyProductSales_Slow @Year=2011,@Month=7;

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;

EXEC lab.usp_MonthlyProductSales_Slow @Year=2011,@Month=7; 

/*
GUIDE G - observing a trigger-created audit:
SELECT TOP(5) Operation,OriginalLogin,ExecutionUser,EventAt
FROM audit.AuditEvent ORDER BY AuditEventId DESC;
Inspect dbo.tr_Product_Audit using OBJECT_DEFINITION and follow ProductAuditEvent.
https://learn.microsoft.com/en-us/sql/t-sql/statements/create-trigger-transact-sql
https://learn.microsoft.com/en-us/sql/relational-databases/triggers/create-dml-triggers-to-handle-multiple-rows-of-data
*/
-- P1.18 [4] Update TWO Product names in a rollback transaction. Prove two new
-- UPDATE audit events and two bridges were written; inspect before/after JSON.
-- Roll back and prove product values AND audit event count return to baseline.
-- Explain why selecting one scalar from inserted would be incorrect.

/*
GUIDE H - permissions and execution context (DBA first runs AdminSetup):
SELECT ORIGINAL_LOGIN() AS OriginalLogin,USER_NAME() AS ExecutionUser;
EXECUTE AS USER='LabWarehouse';
SELECT TOP(3) ProductCode,QuantityOnHand FROM reporting.v_StockOnHand;
REVERT;
SELECT USER_NAME() AS RestoredUser;
https://learn.microsoft.com/en-us/sql/t-sql/statements/grant-transact-sql
https://learn.microsoft.com/en-us/sql/t-sql/statements/deny-transact-sql
https://learn.microsoft.com/en-us/sql/t-sql/statements/execute-as-transact-sql
https://learn.microsoft.com/en-us/sql/t-sql/statements/revert-transact-sql
*/

-- -- Hadi
-- Capture audit baseline
DECLARE @InitialAuditId BIGINT;

SELECT @InitialAuditId = ISNULL(MAX(AuditEventId), 0)
FROM audit.AuditEvent;

BEGIN TRANSACTION;

-- Before update
SELECT ProductCode, ProductName
FROM dbo.Product
WHERE ProductCode IN ('71053', '22900');

-- Update two products
UPDATE dbo.Product
SET ProductName = ProductName + N' TEST'
WHERE ProductCode IN ('71053', '22900');

-- After update
SELECT ProductCode, ProductName
FROM dbo.Product
WHERE ProductCode IN ('71053', '22900');

-- Inspect the two audit events and their bridges
SELECT p.ProductCode, ae.AuditEventId, ae.Operation, ae.OldValue, ae.NewValue,
       ae.OriginalLogin, ae.ExecutionUser
FROM audit.AuditEvent ae
    INNER JOIN audit.ProductAuditEvent pae ON pae.AuditEventId = ae.AuditEventId
    INNER JOIN dbo.Product p ON p.ProductId = pae.ProductId
WHERE ae.AuditEventId > @InitialAuditId AND
      ae.Operation = 'UPDATE'
ORDER BY ae.AuditEventId;

-- Count newly created audit events
SELECT COUNT(*) AS NewAuditEvents
FROM audit.AuditEvent
WHERE AuditEventId > @InitialAuditId;

-- Roll back
ROLLBACK TRANSACTION;

-- Verify original product names
SELECT ProductCode, ProductName
FROM dbo.Product
WHERE ProductCode IN ('71053', '22900');

-- Verify audit records were rolled back
SELECT COUNT(*) AS RemainingNewAuditEvents
FROM audit.AuditEvent
WHERE AuditEventId > @InitialAuditId;

-- -- To capture new audit events correctly, put this immediately after 
-- -- BEGIN TRANSACTION and before updating:
-- DECLARE @InitialAuditId INT;

-- SELECT @InitialAuditId = ISNULL(MAX(AuditEventId), 0)
-- FROM audit.AuditEvent;

-- -- Then inspect new records using:
-- SELECT *
-- FROM audit.AuditEvent
-- WHERE AuditEventId > @InitialAuditId;

-- P1.19 [4] DBA: run AdminSetup database-role section, then return RoleName,
-- MemberName from sys.database_role_members for the five named lab roles.
-- Explain role membership versus object permission grants.

-- -- Hadi
SELECT r.name AS RoleName, m.name AS MemberName
FROM sys.database_role_members drm
    INNER JOIN sys.database_principals r ON drm.role_principal_id = r.principal_id
    INNER JOIN sys.database_principals m ON drm.member_principal_id = m.principal_id
WHERE r.name IN
(
    'lab_clerk',
    'lab_warehouse',
    'lab_analyst',
    'lab_auditor',
    'lab_application'
)
ORDER BY r.name, m.name;

-- Sanity check
SELECT
    name,
    type_desc
FROM sys.database_principals
WHERE name LIKE 'Lab%';

-- P1.20 [4] As LabWarehouse, prove the stock view succeeds but SELECT directly
-- from dbo.StockMovement fails with error 229. Catch ONLY the expected failure,
-- always REVERT, and show original/restored execution context.

-- -- Hadi
SELECT ORIGINAL_LOGIN() AS OriginalLogin, USER_NAME() AS ExecutionUser;

EXECUTE AS USER = 'LabWarehouse';

BEGIN TRY

    -- This should succeed
    SELECT TOP (3) ProductCode, QuantityOnHand
    FROM reporting.v_StockOnHand;

    -- This should fail with error 229
    SELECT TOP (3) *
    FROM dbo.StockMovement;

END TRY
BEGIN CATCH

    IF ERROR_NUMBER() <> 229
    BEGIN
        REVERT;
        THROW;
    END;

    SELECT ERROR_NUMBER() AS ExpectedPermissionError,
           ERROR_MESSAGE() AS ErrorMessage;

END CATCH;

-- Always restore the original execution context
REVERT;

SELECT ORIGINAL_LOGIN() AS OriginalLogin, USER_NAME() AS RestoredUser;

-- P1.21 [5] Return OrderNumber, TotalAmount, PaidAmount, RefundAmount, Balance
-- for orders with any payment, sorted by OrderNumber. Use v_OrderBalance.
-- Explain gross payments versus NetReceipts and why refunds are not negative sales lines.

-- -- Hadi
SELECT OrderNumber, TotalAmount, PaidAmount, RefundAmount, Balance
FROM reporting.v_OrderBalance
WHERE PaidAmount > 0
ORDER BY OrderNumber;

-- Sanity check
SELECT *
FROM reporting.v_OrderBalance
WHERE OrderNumber = 536365;

-- P1.22 [5] Return SourceLineCode, OrderedQuantity, ShippedQuantity,
-- RemainingQuantity for each partially shipped line, sorted by SourceLineCode.
-- First aggregate ShipmentLine at the sales-line grain, then join; include the
-- difference between a line's partial fulfillment and a header's status label.

-- -- Hadi
WITH ShipmentTotals AS
(
    SELECT r.SalesOrderLineId, SUM(sl.Quantity) AS ShippedQuantity
    FROM rel.SalesOrderLineShipmentLine r
    INNER JOIN dbo.ShipmentLine sl ON sl.ShipmentLineId = r.ShipmentLineId
    GROUP BY r.SalesOrderLineId
)
SELECT sol.SourceLineCode, sol.Quantity AS OrderedQuantity, st.ShippedQuantity,
       sol.Quantity - st.ShippedQuantity AS RemainingQuantity
FROM dbo.SalesOrderLine sol
INNER JOIN ShipmentTotals st ON st.SalesOrderLineId = sol.SalesOrderLineId
WHERE st.ShippedQuantity > 0 AND
      st.ShippedQuantity < sol.Quantity
ORDER BY sol.SourceLineCode;

-- Sanity check
WITH ShipmentTotals AS
(
    SELECT r.SalesOrderLineId, SUM(sl.Quantity) AS ShippedQuantity
    FROM rel.SalesOrderLineShipmentLine r
    INNER JOIN dbo.ShipmentLine sl ON sl.ShipmentLineId = r.ShipmentLineId
    GROUP BY r.SalesOrderLineId
)
SELECT sol.SourceLineCode, sol.Quantity AS OrderedQuantity, st.ShippedQuantity
FROM dbo.SalesOrderLine sol
INNER JOIN ShipmentTotals st ON st.SalesOrderLineId = sol.SalesOrderLineId
WHERE st.ShippedQuantity >= sol.Quantity
ORDER BY sol.SourceLineCode;

-- P1.23 [5] Identify both cases in reporting.v_BusinessAnomalies. Return
-- AnomalyType, BusinessCode, Measure ordered by AnomalyType.
-- Explain why each is a business investigation, not broken arithmetic or an FK.

-- -- Hadi
SELECT AnomalyType, BusinessCode, Measure
FROM reporting.v_BusinessAnomalies
ORDER BY AnomalyType;

-- Sanity check
SELECT AnomalyType, COUNT(*) AS AnomalyCount
FROM reporting.v_BusinessAnomalies
GROUP BY AnomalyType
ORDER BY AnomalyType;

-- P1.24 [5] Deliver a product activity report: ProductCode, OrderedUnits,
-- SalesAmount, QuantityOnHand. Include every Product, even with no stock position.
-- Sort by ProductCode. Use separately aggregated sales and inventory to avoid
-- multiplying sales by movements. Explain report grain and show total sales reconciliation.
/*
GUIDE I - a gentle first derived table before Part 2's deeper nested queries:
SELECT s.SupplierCode,COALESCE(x.PurchaseCount,0) AS PurchaseCount
FROM dbo.Supplier s
LEFT JOIN
(
 SELECT SupplierId,COUNT(*) AS PurchaseCount
 FROM rel.SupplierPurchaseOrder GROUP BY SupplierId
) x ON x.SupplierId=s.SupplierId;
The parentheses produce one row per supplier BEFORE the outer join.
COALESCE supplies zero only for an absent aggregate, not for invalid input.
https://learn.microsoft.com/en-us/sql/t-sql/queries/from-transact-sql
https://learn.microsoft.com/en-us/sql/t-sql/language-elements/coalesce-transact-sql
*/

-- -- Hadi
WITH ProductSales AS
(
    SELECT ProductCode, SUM(Quantity) AS OrderedUnits, SUM(LineAmount) AS SalesAmount
    FROM reporting.v_SalesDetail
    GROUP BY ProductCode
),
ProductInventory AS
(
    SELECT ProductCode, SUM(QuantityOnHand) AS QuantityOnHand
    FROM reporting.v_StockOnHand
    GROUP BY ProductCode
)
SELECT
    p.ProductCode,
    COALESCE(ps.OrderedUnits, 0) AS OrderedUnits,
    COALESCE(ps.SalesAmount, 0) AS SalesAmount,
    COALESCE(pi.QuantityOnHand, 0) AS QuantityOnHand
FROM dbo.Product p
LEFT JOIN ProductSales ps ON ps.ProductCode = p.ProductCode
LEFT JOIN ProductInventory pi ON pi.ProductCode = p.ProductCode
ORDER BY p.ProductCode;

-- Sanity check 1 – Sales reconciliation
SELECT SUM(LineAmount) AS TotalSales
FROM reporting.v_SalesDetail;

-- Sanity check 2 – Inventory reconciliation
SELECT SUM(QuantityOnHand) AS TotalInventory
FROM reporting.v_StockOnHand;

-- Sanity check 3 – Confirm every product is included
SELECT COUNT(*) AS TotalProducts
FROM dbo.Product;

SELECT COUNT(*) AS ReportProducts
FROM
(
    SELECT p.ProductCode
    FROM dbo.Product p
    LEFT JOIN
    (
        SELECT ProductCode
        FROM reporting.v_SalesDetail
        GROUP BY ProductCode
    ) s ON s.ProductCode = p.ProductCode
) x;