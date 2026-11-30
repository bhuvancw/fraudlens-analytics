-- FraudLens: tables that record the results of the model validation checks.

USE FraudLens;
GO

IF OBJECT_ID('dq.check_run', 'U') IS NULL
CREATE TABLE dq.check_run (
    run_id      INT IDENTITY(1,1) NOT NULL,
    started_at  DATETIME2(0) NOT NULL CONSTRAINT DF_check_run_started DEFAULT SYSUTCDATETIME(),
    finished_at DATETIME2(0) NULL,
    CONSTRAINT PK_check_run PRIMARY KEY (run_id)
);
GO

IF OBJECT_ID('dq.check_result', 'U') IS NULL
CREATE TABLE dq.check_result (
    result_id      INT IDENTITY(1,1) NOT NULL,
    run_id         INT           NOT NULL,
    check_group    VARCHAR(30)   NOT NULL,
    check_name     VARCHAR(100)  NOT NULL,
    expected_value DECIMAL(20,2) NULL,
    actual_value   DECIMAL(20,2) NULL,
    status         VARCHAR(4)    NOT NULL,
    checked_at     DATETIME2(0)  NOT NULL CONSTRAINT DF_check_result_checked DEFAULT SYSUTCDATETIME(),
    CONSTRAINT PK_check_result PRIMARY KEY (result_id),
    CONSTRAINT FK_check_result_run FOREIGN KEY (run_id) REFERENCES dq.check_run (run_id),
    CONSTRAINT CK_check_result_status CHECK (status IN ('PASS', 'FAIL', 'INFO'))
);
GO