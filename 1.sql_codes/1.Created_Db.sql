
--Create Database 
Create Database Financial_Fraud 
go 
-- Create Tables 
CREATE TABLE [dbo].[synthetic_fraud_dataset](
	[transaction_id] [int] NOT NULL,
	[user_id] [int] NOT NULL,
	[amount] [nvarchar](50) NOT NULL,
	[transaction_type] [nvarchar](50) NOT NULL,
	[merchant_category] [nvarchar](50) NOT NULL,
	[country] [nvarchar](50) NOT NULL,
	[hour] [int] NOT NULL,
	[device_risk_score] [nvarchar](50) NOT NULL,
	[ip_risk_score] [nvarchar](50) NOT NULL,
	[is_fraud] [nvarchar](50) NOT NULL
)


