# Database Creation
CREATE SCHEMA hospital_readmissions_analysis;

SHOW SCHEMAS;

-- 1. Enable local file loading on the server
SET GLOBAL local_infile = 1;

-- 2. Using Database
USE hospital_readmissions_analysis;

-- 3. Create the 50-column table matching the UCI Diabetes dataset
CREATE TABLE IF NOT EXISTS diabetic_data_raw (
    encounter_id BIGINT,
    patient_nbr BIGINT,
    race VARCHAR(50),
    gender VARCHAR(30),
    age VARCHAR(20),
    weight VARCHAR(20),
    admission_type_id INT,
    discharge_disposition_id INT,
    admission_source_id INT,
    time_in_hospital INT,
    payer_code VARCHAR(20),
    medical_specialty VARCHAR(100),
    num_lab_procedures INT,
    num_procedures INT,
    num_medications INT,
    number_outpatient INT,
    number_emergency INT,
    number_inpatient INT,
    diag_1 VARCHAR(20),
    diag_2 VARCHAR(20),
    diag_3 VARCHAR(20),
    number_diagnoses INT,
    max_glu_serum VARCHAR(20),
    A1Cresult VARCHAR(20),
    metformin VARCHAR(20),
    repaglinide VARCHAR(20),
    nateglinide VARCHAR(20),
    chlorpropamide VARCHAR(20),
    glimepiride VARCHAR(20),
    acetohexamide VARCHAR(20),
    glipizide VARCHAR(20),
    glyburide VARCHAR(20),
    tolbutamide VARCHAR(20),
    pioglitazone VARCHAR(20),
    rosiglitazone VARCHAR(20),
    acarbose VARCHAR(20),
    miglitol VARCHAR(20),
    troglitazone VARCHAR(20),
    tolazamide VARCHAR(20),
    examide VARCHAR(20),
    citoglipton VARCHAR(20),
    insulin VARCHAR(20),
    `glyburide-metformin` VARCHAR(20),
    `glipizide-metformin` VARCHAR(20),
    `glimepiride-pioglitazone` VARCHAR(20),
    `metformin-rosiglitazone` VARCHAR(20),
    `metformin-pioglitazone` VARCHAR(20),
    `change` VARCHAR(20),
    diabetesMed VARCHAR(20),
    readmitted VARCHAR(20)
);

-- 4. Load your CSV data into the table
LOAD DATA LOCAL INFILE 'C:/Users/admin/Desktop/CodeJam/Data Analytics/MySql/Patient Readmission Healthcare Project/diabetic_data_raw.csv'
INTO TABLE diabetic_data_raw
FIELDS TERMINATED BY ',' 
ENCLOSED BY '"' 
LINES TERMINATED BY '\r\n'
IGNORE 1 ROWS;

-- 5. Verify row count (should be ~101,766 rows)
SELECT 
    COUNT(*) AS total_rows
FROM
    diabetic_data_raw;

SELECT 
    *
FROM
    diabetic_data_raw
LIMIT 5;

-- 6. Imported Second Table
SELECT 
    COUNT(*)
FROM
    ids_mapping_raw;

SELECT 
    *
FROM
    ids_mapping_raw
LIMIT 5;

# Handling NULL Values
UPDATE diabetic_data_raw 
SET 
    race = NULLIF(race, '?'),
    weight = NULLIF(weight, '?'),
    payer_code = NULLIF(payer_code, '?'),
    medical_specialty = NULLIF(medical_specialty, '?'),
    diag_1 = NULLIF(diag_1, '?'),
    diag_2 = NULLIF(diag_2, '?'),
    diag_3 = NULLIF(diag_3, '?');

SET SQL_SAFE_UPDATES = 0;

# Finding the percentage of null values
SELECT 
    ROUND(SUM(weight IS NULL) / COUNT(*) * 100, 2) AS pct_missing_weight, -- This data is not worthy , so remove it as 97% is empty
    ROUND(SUM(payer_code IS NULL) / COUNT(*) * 100,
            2) AS pct_missing_payer_code,
    ROUND(SUM(medical_specialty IS NULL) / COUNT(*) * 100,
            2) AS pct_missing_medical_specialty
FROM
    diabetic_data_raw;

# Removing the duplicates
SELECT 
    patient_nbr, COUNT(*) AS encounter_count_per_patient -- Patient appointment more than once
FROM
    diabetic_data_raw
GROUP BY patient_nbr
HAVING COUNT(*) > 1
ORDER BY encounter_count_per_patient DESC
LIMIT 10;

-- Now we will be setting each patient only first visit and storing in a single table
CREATE TABLE diabetic_data_dedup AS SELECT t.* FROM
    diabetic_data_raw AS t
        INNER JOIN
    (SELECT 
        patient_nbr, MIN(encounter_id) AS first_encounter
    FROM
        diabetic_data_raw
    GROUP BY patient_nbr) AS first_visit 
        ON t.patient_nbr = first_visit.patient_nbr
        AND t.encounter_id = first_visit.first_encounter; -- encounter has to be same and the patient_nbr too

SELECT COUNT(*) AS Total_Patients -- 71518 . (i.e previously 100184)
FROM diabetic_data_dedup;

# For readmission we have to remove people who are dead or have been completely discharged or been just shifted to their hospice(eg.home)
SELECT 
    discharge_disposition_id, COUNT(*) AS discharged_encounter
FROM
    diabetic_data_raw
GROUP BY discharge_disposition_id
ORDER BY discharged_encounter DESC;-- Eg. Here discharge_disposition_id = 11 -> Expired - 1642

SELECT *
FROM ids_mapping_raw
WHERE description LIKE '%Expired%' -- Data to be excluded :- 11 , 13, 14, 19, 20, 21, 26
	  OR description LIKE '%deceased%'
      OR description LIKE '%hospice%';

-- Deletion Of Exclusion Data
DELETE FROM diabetic_data_dedup 
WHERE discharge_disposition_id IN (11 , 13, 14, 19, 20, 21, 26);

SELECT COUNT(*) AS Total_Patients -- 69973 . (i.e previously 71518)
FROM diabetic_data_dedup;

SELECT * 
FROM diabetic_data_dedup
LIMIT 5;

# Setting up a new table for discharge_disposition and admission source mapping to give them proper label and not numbers in dedup
SELECT * FROM ids_mapping_raw;

CREATE TABLE discharge_disposition_map (
    discharge_disposition_id INT,
    description VARCHAR(150)
);

CREATE TABLE admission_source_map (
    admission_source_id INT,
    description VARCHAR(150)
);

DESCRIBE discharge_disposition_map;
DESCRIBE admission_source_map;

ALTER TABLE ids_mapping_raw
MODIFY description VARCHAR(150);

INSERT INTO discharge_disposition_map(discharge_disposition_id , description) VALUES
(1, 'Discharged to home'),
(2, 'Discharged/transferred to another short term hospital'),
(3, 'Discharged/transferred to SNF'),
(4, 'Discharged/transferred to ICF'),
(5, 'Discharged/transferred to another type of inpatient care institution'),
(6, 'Discharged/transferred to home with home health service'),
(7, 'Left AMA'),
(8, 'Discharged/transferred to home under care of Home IV provider'),
(9, 'Admitted as an inpatient to this hospital'),
(10, 'Neonate discharged to another hospital for neonatal aftercare'),
(11, 'Expired'),
(12, 'Still patient or expected to return for outpatient services'),
(13, 'Hospice / home'),
(14, 'Hospice / medical facility'),
(15, 'Discharged/transferred within this institution to Medicare approved swing bed'),
(16, 'Discharged/transferred/referred another institution for outpatient services'),
(17, 'Discharged/transferred/referred to this institution for outpatient services'),
(18, 'NULL'),
(19, 'Expired at home. Medicaid only, hospice.'),
(20, 'Expired in a medical facility. Medicaid only, hospice.'),
(21, 'Expired, place unknown. Medicaid only, hospice.'),
(22, 'Discharged/transferred to another rehab fac including rehab units of a hospital.'),
(23, 'Discharged/transferred to a long term care hospital.'),
(24, 'Discharged/transferred to a nursing facility certified under Medicaid but not certified under Medicare.'),
(25, 'Not Mapped'),
(26, 'Unknown/Invalid'),
(27, 'Discharged/transferred to a federal health care facility.'),
(28, 'Discharged/transferred/referred to a psychiatric hospital of psychiatric distinct part unit of a hospital'),
(29, 'Discharged/transferred to a Critical Access Hospital (CAH).'),
(30, 'Discharged/transferred to another Type of Health Care Institution not Defined Elsewhere');

INSERT INTO admission_source_map (admission_source_id , description) VALUES
(1, 'Physician Referral'),
(2, 'Clinic Referral'),
(3, 'HMO Referral'),
(4, 'Transfer from a hospital'),
(5, 'Transfer from a Skilled Nursing Facility (SNF)'),
(6, 'Transfer from another health care facility'),
(7, 'Emergency Room'),
(8, 'Court/Law Enforcement'),
(9, 'Not Available'),
(10, 'Transfer from critial access hospital'),
(11, 'Normal Delivery'),
(12, 'Premature Delivery'),
(13, 'Sick Baby'),
(14, 'Extramural Birth'),
(15, 'Not Available'),
(17, 'NULL'),
(18, 'Transfer From Another Home Health Agency'),
(19, 'Readmission to Same Home Health Agency'),
(20, 'Not Mapped'),
(21, 'Unknown/Invalid'),
(22, 'Transfer from hospital inpt/same fac reslt in a sep claim'),
(23, 'Born inside this hospital'),
(24, 'Born outside this hospital'),
(25, 'Transfer from Ambulatory Surgery Center'),
(26, 'Transfer from Hospice');

SELECT * FROM discharge_disposition_map; # Patients discharge report
SELECT * FROM admission_source_map; # From where the patients being referred

# Fixing the age section
SELECT age_midpoint FROM diabetic_data_dedup LIMIT 10; 

ALTER TABLE diabetic_data_dedup 
ADD COLUMN age_midpoint INT;

UPDATE diabetic_data_dedup 
SET age_midpoint =
    CASE
        WHEN age = '[0-10)' THEN 5
        WHEN age = '[10-20)' THEN 15
        WHEN age = '[20-30)' THEN 25
        WHEN age = '[30-40)' THEN 35
        WHEN age = '[40-50)' THEN 45
        WHEN age = '[50-60)' THEN 55
        WHEN age = '[60-70)' THEN 65
        WHEN age = '[70-80)' THEN 75
        WHEN age = '[80-90)' THEN 85
        WHEN age = '[90-100)' THEN 95
    END;

#-----------------------------------------------------------EXPLORATORY ANALYSIS----------------------------------------------------------------#

SELECT readmitted,
COUNT(*) AS encounter_count,
ROUND(COUNT(*)/ (SELECT COUNT(*) FROM diabetic_data_dedup) * 100,1) AS pct_of_total
FROM diabetic_data_dedup
GROUP BY readmitted
ORDER BY encounter_count DESC;

SELECT age, age_midpoint,
COUNT(*) AS total_encounters,
SUM(readmitted = "<30") AS readmitted_under_30, -- Under 30 Days Of Appointment
ROUND(SUM(readmitted = "<30")/(COUNT(*))*100,2) AS readmission_rate_pct
FROM diabetic_data_dedup
GROUP BY age,age_midpoint
ORDER BY age_midpoint;

SELECT m.description AS admission_type, -- Reason Of Readmission
COUNT(*) AS total_encounters,
ROUND(SUM(d.readmitted = "<30")/(COUNT(*))*100,2) AS readmission_rate_pct
FROM diabetic_data_dedup AS d
JOIN ids_mapping_raw AS m
ON d.admission_type_id = m.admission_type_id
GROUP BY m.description
ORDER BY readmission_rate_pct DESC;

# ADVANCE SQL QUERIES

WITH patient_risk_base AS (
SELECT 
      encounter_id,
      patient_nbr,
      age_midpoint,
      time_in_hospital,
      num_medications,
      num_lab_procedures,
      number_diagnoses,
      number_inpatient,
      number_outpatient,
      number_emergency,
      diag_1,
      readmitted,
      CASE WHEN readmitted = '<30' THEN 1 ELSE 0 END AS is_readmitted_30
      FROM diabetic_data_dedup
)
SELECT * FROM patient_risk_base
LIMIT 20;

-- Which age group having the heaviest meadication load?
WITH patient_risk_base1 AS(
      SELECT
      encounter_id,
      age_midpoint,
	  admission_type_id,
	  num_medications,
      readmitted,
      CASE WHEN readmitted = '<30' THEN 1 ELSE 0 END AS is_readmitted_30
      FROM diabetic_data_dedup
)
SELECT t.encounter_id,m.description,t.age_midpoint,t.num_medications,
DENSE_RANK() OVER(PARTITION BY age_midpoint ORDER BY num_medications DESC) AS med_rank_age_group
FROM patient_risk_base1 t
JOIN ids_mapping_raw m
ON t.admission_type_id = m.admission_type_id
ORDER BY age_midpoint,med_rank_age_group
LIMIT 200;

-- Using the Nlite for segregation to chck the risk level high risk- 1
WITH patient_risk_base2 AS(
      SELECT
      encounter_id,
      number_inpatient,
      readmitted,
      CASE WHEN readmitted = '<30' THEN 1 ELSE 0 END AS is_readmitted_30
      FROM diabetic_data_dedup
)
SELECT encounter_id,
      number_inpatient,
      NTILE(4) OVER(ORDER BY number_inpatient DESC) as risk_quartile
      FROM patient_risk_base2;

# Risk Analysis
SELECT
	encounter_id, 
    num_medications, 
    CASE
		WHEN num_medications <= 10 THEN 'Low'
        WHEN num_medications BETWEEN 11 AND 20 THEN 'Medium'
        ELSE 'High'
	END AS medication_burden_tier, 
    CASE
		WHEN number_diagnoses <= 5 THEN 'Low Complexity'
        WHEN number_diagnoses BETWEEN 6 AND 9 THEN 'Moderate Complexity'
        ELSE 'High Complexity'
	END AS diagnosis_complexity_tier
FROM diabetic_data_dedup;


# -------------------------------------BUSINESS INSIGHTS-------------------------------------#
# Finding 1. Top diagnosis categories driving readmission(Helps in improving the healthcare facilities)
WITH diag_categories AS (
SELECT 
      encounter_id,
	  readmitted,
      CASE 
          WHEN diag_1 LIKE '250%' THEN "Diabetes"
          WHEN CAST(LEFT(diag_1,3) AS UNSIGNED) BETWEEN 390 AND 459 THEN "Circulatory"
          WHEN CAST(LEFT(diag_1,3) AS UNSIGNED) BETWEEN 460 AND 519 THEN "Respiratory"
          WHEN CAST(LEFT(diag_1,3) AS UNSIGNED) BETWEEN 520 AND 579 THEN "Digestive"
          WHEN CAST(LEFT(diag_1,3) AS UNSIGNED) BETWEEN 580 AND 629 THEN "Genitourinary"
          WHEN CAST(LEFT(diag_1,3) AS UNSIGNED) BETWEEN 800 AND 999 THEN "Injury And Poisoning"
          ELSE "Other"
	  END AS diaganosis_category,
      CASE WHEN readmitted = '<30' THEN 1 ELSE 0 END AS is_readmitted_30
      FROM diabetic_data_dedup
      WHERE diag_1 IS NOT NULL
)
SELECT 
      diaganosis_category,
      COUNT(*) AS total_encounters,
      ROUND(AVG(is_readmitted_30)*100,1) AS readmission_rate_pct
FROM diag_categories
GROUP BY diaganosis_category
HAVING AVG(is_readmitted_30) > ( SELECT AVG(is_readmitted_30) FROM diag_categories) -- Above Average
ORDER BY readmission_rate_pct DESC;

-- Finding 2. Does a medication change at discharge affect readmission?(Means something caught and took care of , insightful for fututre patints)
SELECT
      `change`,
      COUNT(*) AS total_encounters,
      ROUND(SUM(readmitted = '<30')/COUNT(*) *100,2) AS readmission_rate_pct
FROM diabetic_data_dedup
GROUP BY `change`;

-- Finding 3. Discharge disposition impact
SELECT 
      m.description AS discharge_disposition,
      COUNT(*) AS total_encounters,
      ROUND(SUM(d.readmitted = '<30')/COUNT(*) *100,2) AS readmission_rate_pct
      FROM diabetic_data_dedup d
      JOIN discharge_disposition_map m
      ON d.discharge_disposition_id = m.discharge_disposition_id
WHERE m.description <> "Not Mapped" -- Unnecessary
GROUP BY m.description
HAVING COUNT(*) > 100
ORDER BY readmission_rate_pct DESC;


-- Finding 4. A1C testing and readmission -> (Blood Sugar)
SELECT
	A1Cresult, 
    COUNT(*) as total_encounters, 
	ROUND(SUM(readmitted = '<30') / COUNT(*) * 100, 1) AS readmission_rate_pct
FROM diabetic_data_dedup
GROUP BY A1Cresult;












