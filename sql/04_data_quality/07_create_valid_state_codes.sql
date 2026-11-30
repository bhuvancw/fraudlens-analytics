-- Reference list of valid US state and territory codes used by the model checks.

USE FraudLens;
GO

IF OBJECT_ID('dq.valid_state_code', 'U') IS NULL
CREATE TABLE dq.valid_state_code (
    state_code CHAR(2) NOT NULL,
    CONSTRAINT PK_valid_state_code PRIMARY KEY (state_code)
);
GO

INSERT INTO dq.valid_state_code (state_code)
SELECT v.state_code
FROM (VALUES ('AL'),('AK'),('AZ'),('AR'),('CA'),('CO'),('CT'),('DE'),('FL'),('GA'),('HI'),('ID'),('IL'),('IN'),
             ('IA'),('KS'),('KY'),('LA'),('ME'),('MD'),('MA'),('MI'),('MN'),('MS'),('MO'),('MT'),('NE'),('NV'),
             ('NH'),('NJ'),('NM'),('NY'),('NC'),('ND'),('OH'),('OK'),('OR'),('PA'),('RI'),('SC'),('SD'),('TN'),
             ('TX'),('UT'),('VT'),('VA'),('WA'),('WV'),('WI'),('WY'),('DC'),('PR'),('VI'),('GU'),('AS'),('MP')
     ) AS v (state_code)
WHERE NOT EXISTS (SELECT 1 FROM dq.valid_state_code x WHERE x.state_code = v.state_code);
GO