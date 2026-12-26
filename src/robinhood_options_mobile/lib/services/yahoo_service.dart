import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/main.dart' show auth;
import 'package:robinhood_options_mobile/model/forex_historicals.dart';
import 'package:robinhood_options_mobile/model/forex_quote.dart';
import 'package:robinhood_options_mobile/model/fundamentals.dart';
import 'package:robinhood_options_mobile/model/insider_transaction.dart';
import 'package:robinhood_options_mobile/model/institutional_ownership.dart';
import 'package:robinhood_options_mobile/model/instrument.dart';
import 'package:robinhood_options_mobile/model/instrument_historical.dart';
import 'package:robinhood_options_mobile/model/quote.dart';

// Yahoo Finance screener ID with display name
class ScreenerId {
  final String id;
  final String display;
  const ScreenerId(this.id, this.display);
}

class YahooService {
  static const Duration _unauthorizedCooldown = Duration(minutes: 5);

  final http.Client httpClient;
  String? _crumb;
  String? _cookie;
  Future<void>? _crumbFetchFuture;
  DateTime? _unauthorizedCooldownUntil;

  YahooService({http.Client? httpClient})
      : httpClient = httpClient ?? http.Client();

  // List of supported Yahoo Finance screener IDs (scrIds) with display names
  // Organized by category for better user experience
  static const List<ScreenerId> scrIds = [
    // === Popular & Most Used ===
    ScreenerId('most_actives', 'Most Actives'),
    ScreenerId('growth_technology_stocks', 'Growth Technology Stocks'),
    ScreenerId('undervalued_growth_stocks', 'Undervalued Growth Stocks'),
    ScreenerId('undervalued_large_caps', 'Undervalued Large Caps'),
    ScreenerId('aggressive_small_caps', 'Aggressive Small Caps'),
    ScreenerId('small_cap_gainers', 'Small Cap Gainers'),
    // ScreenerId('high_dividend_stocks', 'High Dividend Stocks'),
    // === Day Performance ===
    ScreenerId('day_gainers', 'Day Gainers'),
    ScreenerId('day_gainers_americas', 'Day Gainers (Americas)'),
    ScreenerId('day_gainers_asia', 'Day Gainers (Asia)'),
    ScreenerId('day_gainers_au', 'Day Gainers (AU)'),
    ScreenerId('day_gainers_br', 'Day Gainers (BR)'),
    ScreenerId('day_gainers_ca', 'Day Gainers (CA)'),
    ScreenerId('day_gainers_de', 'Day Gainers (DE)'),
    ScreenerId('day_gainers_dji', 'Day Gainers (DJI)'),
    ScreenerId('day_gainers_es', 'Day Gainers (ES)'),
    ScreenerId('day_gainers_europe', 'Day Gainers (Europe)'),
    ScreenerId('day_gainers_fr', 'Day Gainers (FR)'),
    ScreenerId('day_gainers_gb', 'Day Gainers (GB)'),
    ScreenerId('day_gainers_hk', 'Day Gainers (HK)'),
    ScreenerId('day_gainers_in', 'Day Gainers (IN)'),
    ScreenerId('day_gainers_it', 'Day Gainers (IT)'),
    ScreenerId('day_gainers_ndx', 'Day Gainers (NDX)'),
    ScreenerId('day_gainers_nz', 'Day Gainers (NZ)'),
    ScreenerId('day_gainers_sg', 'Day Gainers (SG)'),
    ScreenerId('day_losers', 'Day Losers'),
    ScreenerId('day_losers_americas', 'Day Losers (Americas)'),
    ScreenerId('day_losers_asia', 'Day Losers (Asia)'),
    ScreenerId('day_losers_au', 'Day Losers (AU)'),
    ScreenerId('day_losers_br', 'Day Losers (BR)'),
    ScreenerId('day_losers_ca', 'Day Losers (CA)'),
    ScreenerId('day_losers_de', 'Day Losers (DE)'),
    ScreenerId('day_losers_dji', 'Day Losers (DJI)'),
    ScreenerId('day_losers_es', 'Day Losers (ES)'),
    ScreenerId('day_losers_europe', 'Day Losers (Europe)'),
    ScreenerId('day_losers_fr', 'Day Losers (FR)'),
    ScreenerId('day_losers_gb', 'Day Losers (GB)'),
    ScreenerId('day_losers_hk', 'Day Losers (HK)'),
    ScreenerId('day_losers_in', 'Day Losers (IN)'),
    ScreenerId('day_losers_it', 'Day Losers (IT)'),
    ScreenerId('day_losers_ndx', 'Day Losers (NDX)'),
    ScreenerId('day_losers_nz', 'Day Losers (NZ)'),
    ScreenerId('day_losers_sg', 'Day Losers (SG)'),
    // === Sector Specific ===
    ScreenerId('biotechnology', 'Biotechnology'),
    ScreenerId('communication_equipment', 'Communication Equipment'),
    ScreenerId('semiconductors', 'Semiconductors'),
    ScreenerId('software_infrastructure', 'Software - Infrastructure'),
    ScreenerId('application_software', 'Application Software'),
    ScreenerId('asset_management', 'Asset Management'),
    ScreenerId('credit_services', 'Credit Services'),
    ScreenerId('department_stores', 'Department Stores'),
    ScreenerId('education_training_services', 'Education & Training Services'),
    ScreenerId('farm_products', 'Farm Products'),
    ScreenerId('gold', 'Gold'),
    ScreenerId('grocery_stores', 'Grocery Stores'),
    ScreenerId('high_yield_bond', 'High Yield Bond'),
    ScreenerId(
        'information_technology_services', 'Information Technology Services'),
    ScreenerId('insurance_brokers', 'Insurance Brokers'),
    ScreenerId('lodging', 'Lodging'),
    ScreenerId('lumber_wood_production', 'Lumber & Wood Production'),
    ScreenerId(
        'medical_instruments_supplies', 'Medical Instruments & Supplies'),
    ScreenerId('mega_cap_hc', 'Mega Cap HC'),
    ScreenerId('metal_fabrication', 'Metal Fabrication'),
    ScreenerId('most_actives_americas', 'Most Actives (Americas)'),
    ScreenerId('most_actives_asia', 'Most Actives (Asia)'),
    ScreenerId('most_actives_au', 'Most Actives (AU)'),
    ScreenerId('most_actives_br', 'Most Actives (BR)'),
    ScreenerId('most_actives_ca', 'Most Actives (CA)'),
    ScreenerId('most_actives_de', 'Most Actives (DE)'),
    ScreenerId('most_actives_dji', 'Most Actives (DJI)'),
    ScreenerId('most_actives_es', 'Most Actives (ES)'),
    ScreenerId('most_actives_europe', 'Most Actives (Europe)'),
    ScreenerId('most_actives_fr', 'Most Actives (FR)'),
    ScreenerId('most_actives_gb', 'Most Actives (GB)'),
    ScreenerId('most_actives_hk', 'Most Actives (HK)'),
    ScreenerId('most_actives_in', 'Most Actives (IN)'),
    ScreenerId('most_actives_it', 'Most Actives (IT)'),
    ScreenerId('most_actives_ndx', 'Most Actives (NDX)'),
    ScreenerId('most_actives_nz', 'Most Actives (NZ)'),
    ScreenerId('most_actives_sg', 'Most Actives (SG)'),
    ScreenerId('most_watched_tickers', 'Most Watched Tickers'),
    ScreenerId('ms_basic_materials', 'MS Basic Materials'),
    ScreenerId('ms_communication_services', 'MS Communication Services'),
    ScreenerId('ms_consumer_cyclical', 'MS Consumer Cyclical'),
    ScreenerId('ms_consumer_defensive', 'MS Consumer Defensive'),
    ScreenerId('ms_energy', 'MS Energy'),
    ScreenerId('ms_financial_services', 'MS Financial Services'),
    ScreenerId('ms_healthcare', 'MS Healthcare'),
    ScreenerId('ms_industrials', 'MS Industrials'),
    ScreenerId('ms_real_estate', 'MS Real Estate'),
    ScreenerId('ms_technology', 'MS Technology'),
    ScreenerId('ms_utilities', 'MS Utilities'),
    ScreenerId('oil_gas_equipment_services', 'Oil & Gas Equipment & Services'),
    ScreenerId('oil_gas_refining_marketing', 'Oil & Gas Refining & Marketing'),
    ScreenerId('packaging_containers', 'Packaging & Containers'),
    ScreenerId('paper_paper_products', 'Paper & Paper Products'),
    ScreenerId('personal_services', 'Personal Services'),
    ScreenerId(
        'pollution_treatment_controls', 'Pollution Treatment & Controls'),
    ScreenerId('portfolio_anchors', 'Portfolio Anchors'),
    ScreenerId('railroads', 'Railroads'),
    ScreenerId('real_estate_development', 'Real Estate Development'),
    ScreenerId('recreational_vehicles', 'Recreational Vehicles'),
    ScreenerId('reit_diversified', 'REIT - Diversified'),
    ScreenerId('reit_healthcare_facilities', 'REIT - Healthcare Facilities'),
    ScreenerId('reit_hotel_motel', 'REIT - Hotel & Motel'),
    ScreenerId('reit_industrial', 'REIT - Industrial'),
    ScreenerId('reit_office', 'REIT - Office'),
    ScreenerId('reit_residential', 'REIT - Residential'),
    ScreenerId('reit_retail', 'REIT - Retail'),
    ScreenerId('rental_leasing_services', 'Rental & Leasing Services'),
    ScreenerId('residential_construction', 'Residential Construction'),
    ScreenerId('resorts_casinos', 'Resorts & Casinos'),
    ScreenerId('restaurants', 'Restaurants'),
    ScreenerId('scientific_technical_instruments',
        'Scientific & Technical Instruments'),
    ScreenerId(
        'security_protection_services', 'Security & Protection Services'),
    ScreenerId('semiconductor_equipment_materials',
        'Semiconductor Equipment & Materials'),
    ScreenerId('silver', 'Silver'),
    ScreenerId('solid_large_growth_funds', 'Solid Large Growth Funds'),
    ScreenerId('solid_midcap_growth_funds', 'Solid Midcap Growth Funds'),
    ScreenerId('specialty_chemicals', 'Specialty Chemicals'),
    ScreenerId('top_energy_us', 'Top Energy (US)'),
    ScreenerId('top_etfs_us', 'Top ETFs (US)'),
    ScreenerId('top_mutual_funds', 'Top Mutual Funds'),
    ScreenerId('top_mutual_funds_au', 'Top Mutual Funds (AU)'),
    ScreenerId('top_mutual_funds_br', 'Top Mutual Funds (BR)'),
    ScreenerId('top_mutual_funds_ca', 'Top Mutual Funds (CA)'),
    ScreenerId('top_mutual_funds_de', 'Top Mutual Funds (DE)'),
    ScreenerId('top_mutual_funds_es', 'Top Mutual Funds (ES)'),
    ScreenerId('top_mutual_funds_fr', 'Top Mutual Funds (FR)'),
    ScreenerId('top_mutual_funds_gb', 'Top Mutual Funds (GB)'),
    ScreenerId('top_mutual_funds_hk', 'Top Mutual Funds (HK)'),
    ScreenerId('top_mutual_funds_in', 'Top Mutual Funds (IN)'),
    ScreenerId('top_mutual_funds_it', 'Top Mutual Funds (IT)'),
    ScreenerId('top_mutual_funds_nz', 'Top Mutual Funds (NZ)'),
    ScreenerId('top_mutual_funds_sg', 'Top Mutual Funds (SG)'),
    ScreenerId('top_mutual_funds_us', 'Top Mutual Funds (US)'),
    ScreenerId(
        'top_options_implied_volatality', 'Top Options - Implied Volatility'),
    ScreenerId('top_options_open_interest', 'Top Options - Open Interest'),
    ScreenerId('trucking', 'Trucking'),
    ScreenerId('waste_management', 'Waste Management'),
  ];

  /*
    // ScreenerId('foreign_utilities', 'Foreign Utilities'),
    // ScreenerId('gaming_activities', 'Gaming Activities'),
    // ScreenerId('gas_utilities', 'Gas Utilities'),
    // ScreenerId('general_building_materials', 'General Building Materials'),
    // ScreenerId('general_contractors', 'General Contractors'),
    // ScreenerId('general_entertainment', 'General Entertainment'),
    ScreenerId('gold', 'Gold'),
    ScreenerId('grocery_stores', 'Grocery Stores'),
    // ScreenerId('growth_technology_stocks', 'Growth Technology Stocks'),
    // ScreenerId('health_care_plans', 'Health Care Plans'),
    // ScreenerId('healthcare', 'Healthcare'),
    // ScreenerId(
    //     'healthcare_information_services', 'Healthcare Information Services'),
    // ScreenerId('heavy_construction', 'Heavy Construction'),
    ScreenerId('high_yield_bond', 'High Yield Bond'),
    // ScreenerId('home_furnishing_stores', 'Home Furnishing Stores'),
    // ScreenerId('home_furnishings_fixtures', 'Home Furnishings & Fixtures'),
    // ScreenerId('home_health_care', 'Home Health Care'),
    // ScreenerId('home_improvement_stores', 'Home Improvement Stores'),
    // ScreenerId('hospitals', 'Hospitals'),
    // ScreenerId('housewares_accessories', 'Housewares & Accessories'),
    // ScreenerId('independent_oil_gas', 'Independent Oil & Gas'),
    // ScreenerId(
    //     'industrial_electrical_equipment', 'Industrial Electrical Equipment'),
    // ScreenerId(
    //     'industrial_equipment_components', 'Industrial Equipment Components'),
    // ScreenerId(
    //     'industrial_equipment_wholesale', 'Industrial Equipment Wholesale'),
    // ScreenerId('industrial_goods', 'Industrial Goods'),
    // ScreenerId('industrial_metals_minerals', 'Industrial Metals & Minerals'),
    // ScreenerId(
    //     'information_delivery_services', 'Information Delivery Services'),
    ScreenerId(
        'information_technology_services', 'Information Technology Services'),
    ScreenerId('insurance_brokers', 'Insurance Brokers'),
    // ScreenerId(
    //     'internet_information_providers', 'Internet Information Providers'),
    // ScreenerId('internet_service_providers', 'Internet Service Providers'),
    // ScreenerId('internet_software_services', 'Internet Software & Services'),
    // ScreenerId(
    //     'investment_brokerage_national', 'Investment Brokerage - National'),
    // ScreenerId(
    //     'investment_brokerage_regional', 'Investment Brokerage - Regional'),
    // ScreenerId('jewelry_stores', 'Jewelry Stores'),
    // ScreenerId('life_insurance', 'Life Insurance'),
    ScreenerId('lodging', 'Lodging'),
    // ScreenerId('long_distance_carriers', 'Long Distance Carriers'),
    // ScreenerId('longterm_care_facilities', 'Long-Term Care Facilities'),
    ScreenerId('lumber_wood_production', 'Lumber & Wood Production'),
    // ScreenerId('machine_tools_accessories', 'Machine Tools & Accessories'),
    // ScreenerId('major_airlines', 'Major Airlines'),
    // ScreenerId('major_integrated_oil_gas', 'Major Integrated Oil & Gas'),
    // ScreenerId('management_services', 'Management Services'),
    // ScreenerId('marketing_services', 'Marketing Services'),
    // ScreenerId('meat_products', 'Meat Products'),
    // ScreenerId(
    //     'medical_appliances_equipment', 'Medical Appliances & Equipment'),
    // ScreenerId('medical_equipment_wholesale', 'Medical Equipment Wholesale'),
    ScreenerId(
        'medical_instruments_supplies', 'Medical Instruments & Supplies'),
    // ScreenerId(
    //     'medical_laboratories_research', 'Medical Laboratories & Research'),
    ScreenerId('mega_cap_hc', 'Mega Cap HC'),
    ScreenerId('metal_fabrication', 'Metal Fabrication'),
    // ScreenerId('money_center_banks', 'Money Center Banks'),
    // ScreenerId('mortgage_investment', 'Mortgage Investment'),
    // ScreenerId('most_actives', 'Most Actives'),
    ScreenerId('most_actives_americas', 'Most Actives (Americas)'),
    ScreenerId('most_actives_asia', 'Most Actives (Asia)'),
    ScreenerId('most_actives_au', 'Most Actives (AU)'),
    ScreenerId('most_actives_br', 'Most Actives (BR)'),
    ScreenerId('most_actives_ca', 'Most Actives (CA)'),
    ScreenerId('most_actives_de', 'Most Actives (DE)'),
    ScreenerId('most_actives_dji', 'Most Actives (DJI)'),
    ScreenerId('most_actives_es', 'Most Actives (ES)'),
    ScreenerId('most_actives_europe', 'Most Actives (Europe)'),
    ScreenerId('most_actives_fr', 'Most Actives (FR)'),
    ScreenerId('most_actives_gb', 'Most Actives (GB)'),
    ScreenerId('most_actives_hk', 'Most Actives (HK)'),
    ScreenerId('most_actives_in', 'Most Actives (IN)'),
    ScreenerId('most_actives_it', 'Most Actives (IT)'),
    ScreenerId('most_actives_ndx', 'Most Actives (NDX)'),
    ScreenerId('most_actives_nz', 'Most Actives (NZ)'),
    ScreenerId('most_actives_sg', 'Most Actives (SG)'),
    ScreenerId('most_watched_tickers', 'Most Watched Tickers'),
    // ScreenerId('movie_production_theaters', 'Movie Production & Theaters'),
    ScreenerId('ms_basic_materials', 'MS Basic Materials'),
    ScreenerId('ms_communication_services', 'MS Communication Services'),
    ScreenerId('ms_consumer_cyclical', 'MS Consumer Cyclical'),
    ScreenerId('ms_consumer_defensive', 'MS Consumer Defensive'),
    ScreenerId('ms_energy', 'MS Energy'),
    ScreenerId('ms_financial_services', 'MS Financial Services'),
    ScreenerId('ms_healthcare', 'MS Healthcare'),
    ScreenerId('ms_industrials', 'MS Industrials'),
    ScreenerId('ms_real_estate', 'MS Real Estate'),
    ScreenerId('ms_technology', 'MS Technology'),
    ScreenerId('ms_utilities', 'MS Utilities'),
    // ScreenerId(
    //     'multimedia_graphics_software', 'Multimedia & Graphics Software'),
    // ScreenerId('networking_communication_devices',
    //     'Networking & Communication Devices'),
    // ScreenerId('nonmetallic_mineral_mining', 'Nonmetallic Mineral Mining'),
    // ScreenerId('office_supplies', 'Office Supplies'),
    // ScreenerId(
    //     'oil_gas_drilling_exploration', 'Oil & Gas Drilling & Exploration'),
    ScreenerId('oil_gas_equipment_services', 'Oil & Gas Equipment & Services'),
    // ScreenerId('oil_gas_pipelines', 'Oil & Gas Pipelines'),
    ScreenerId('oil_gas_refining_marketing', 'Oil & Gas Refining & Marketing'),
    ScreenerId('packaging_containers', 'Packaging & Containers'),
    ScreenerId('paper_paper_products', 'Paper & Paper Products'),
    // ScreenerId('personal_products', 'Personal Products'),
    ScreenerId('personal_services', 'Personal Services'),
    // ScreenerId(
    //     'photographic_equipment_supplies', 'Photographic Equipment & Supplies'),
    ScreenerId(
        'pollution_treatment_controls', 'Pollution Treatment & Controls'),
    ScreenerId('portfolio_anchors', 'Portfolio Anchors'),
    // ScreenerId('printed_circuit_boards', 'Printed Circuit Boards'),
    // ScreenerId('processed_packaged_goods', 'Processed & Packaged Goods'),
    // ScreenerId('processing_systems_products', 'Processing Systems & Products'),
    // ScreenerId('property_casualty_insurance', 'Property & Casualty Insurance'),
    // ScreenerId('property_management', 'Property Management'),
    // ScreenerId('publishing_books', 'Publishing - Books'),
    // ScreenerId('publishing_newspapers', 'Publishing - Newspapers'),
    // ScreenerId('publishing_periodicals', 'Publishing - Periodicals'),
    ScreenerId('railroads', 'Railroads'),
    ScreenerId('real_estate_development', 'Real Estate Development'),
    // ScreenerId('recreational_goods_other', 'Recreational Goods, Other'),
    ScreenerId('recreational_vehicles', 'Recreational Vehicles'),
    // ScreenerId('regional_airlines', 'Regional Airlines'),
    // ScreenerId('regional_midatlantic_banks', 'Regional Mid-Atlantic Banks'),
    // ScreenerId('regional_midwest_banks', 'Regional Midwest Banks'),
    // ScreenerId('regional_northeast_banks', 'Regional Northeast Banks'),
    // ScreenerId('regional_pacific_banks', 'Regional Pacific Banks'),
    // ScreenerId('regional_southeast_banks', 'Regional Southeast Banks'),
    // ScreenerId('regional_southwest_banks', 'Regional Southwest Banks'),
    ScreenerId('reit_diversified', 'REIT - Diversified'),
    ScreenerId('reit_healthcare_facilities', 'REIT - Healthcare Facilities'),
    ScreenerId('reit_hotel_motel', 'REIT - Hotel & Motel'),
    ScreenerId('reit_industrial', 'REIT - Industrial'),
    ScreenerId('reit_office', 'REIT - Office'),
    ScreenerId('reit_residential', 'REIT - Residential'),
    ScreenerId('reit_retail', 'REIT - Retail'),
    ScreenerId('rental_leasing_services', 'Rental & Leasing Services'),
    // ScreenerId('research_services', 'Research Services'),
    ScreenerId('residential_construction', 'Residential Construction'),
    ScreenerId('resorts_casinos', 'Resorts & Casinos'),
    ScreenerId('restaurants', 'Restaurants'),
    // ScreenerId('rubber_plastics', 'Rubber & Plastics'),
    // ScreenerId('savings_loans', 'Savings & Loans'),
    ScreenerId('scientific_technical_instruments',
        'Scientific & Technical Instruments'),
    ScreenerId(
        'security_protection_services', 'Security & Protection Services'),
    // ScreenerId('security_software_services', 'Security Software & Services'),
    // ScreenerId('semiconductor_broad_line', 'Semiconductor - Broad Line'),
    ScreenerId('semiconductor_equipment_materials',
        'Semiconductor Equipment & Materials'),
    // ScreenerId('semiconductor_integrated_circuits',
    //     'Semiconductor - Integrated Circuits'),
    // ScreenerId('semiconductor_memory_chips', 'Semiconductor - Memory Chips'),
    // ScreenerId('semiconductor_specialized', 'Semiconductor - Specialized'),
    // ScreenerId('services', 'Services'),
    // ScreenerId('shipping', 'Shipping'),
    ScreenerId('silver', 'Silver'),
    // ScreenerId('small_cap_gainers', 'Small Cap Gainers'),
    // ScreenerId('small_tools_accessories', 'Small Tools & Accessories'),
    ScreenerId('solid_large_growth_funds', 'Solid Large Growth Funds'),
    ScreenerId('solid_midcap_growth_funds', 'Solid Midcap Growth Funds'),
    // ScreenerId('specialized_health_services', 'Specialized Health Services'),
    ScreenerId('specialty_chemicals', 'Specialty Chemicals'),
    // ScreenerId('specialty_eateries', 'Specialty Eateries'),
    // ScreenerId('specialty_retail_other', 'Specialty Retail, Other'),
    // ScreenerId('sporting_activities', 'Sporting Activities'),
    // ScreenerId('sporting_goods', 'Sporting Goods'),
    // ScreenerId('sporting_goods_stores', 'Sporting Goods Stores'),
    // ScreenerId(
    //     'staffing_outsourcing_services', 'Staffing & Outsourcing Services'),
    // ScreenerId('steel_iron', 'Steel & Iron'),
    // ScreenerId('surety_title_insurance', 'Surety & Title Insurance'),
    // ScreenerId('synthetics', 'Synthetics'),
    // ScreenerId('technical_services', 'Technical Services'),
    // ScreenerId('technical_system_software', 'Technical System Software'),
    // ScreenerId('technology', 'Technology'),
    // ScreenerId('telecom_services_domestic', 'Telecom Services - Domestic'),
    // ScreenerId('telecom_services_foreign', 'Telecom Services - Foreign'),
    // ScreenerId('textile_apparel_clothing', 'Textile - Apparel Clothing'),
    // ScreenerId('textile_apparel_footwear_accessories',
    //     'Textile - Apparel Footwear & Accessories'),
    // ScreenerId('textile_industrial', 'Textile - Industrial'),
    // ScreenerId('tobacco_products_other', 'Tobacco Products, Other'),
    ScreenerId('top_energy_us', 'Top Energy (US)'),
    // ScreenerId('top_etfs', 'Top ETFs'),
    // ScreenerId('top_etfs_hk', 'Top ETFs (HK)'),
    // ScreenerId('top_etfs_in', 'Top ETFs (IN)'),
    ScreenerId('top_etfs_us', 'Top ETFs (US)'),
    // ScreenerId('top_iv_options_us', 'Top IV Options (US)'),
    ScreenerId('top_mutual_funds', 'Top Mutual Funds'),
    ScreenerId('top_mutual_funds_au', 'Top Mutual Funds (AU)'),
    ScreenerId('top_mutual_funds_br', 'Top Mutual Funds (BR)'),
    ScreenerId('top_mutual_funds_ca', 'Top Mutual Funds (CA)'),
    ScreenerId('top_mutual_funds_de', 'Top Mutual Funds (DE)'),
    ScreenerId('top_mutual_funds_es', 'Top Mutual Funds (ES)'),
    ScreenerId('top_mutual_funds_fr', 'Top Mutual Funds (FR)'),
    ScreenerId('top_mutual_funds_gb', 'Top Mutual Funds (GB)'),
    ScreenerId('top_mutual_funds_hk', 'Top Mutual Funds (HK)'),
    ScreenerId('top_mutual_funds_in', 'Top Mutual Funds (IN)'),
    ScreenerId('top_mutual_funds_it', 'Top Mutual Funds (IT)'),
    ScreenerId('top_mutual_funds_nz', 'Top Mutual Funds (NZ)'),
    ScreenerId('top_mutual_funds_sg', 'Top Mutual Funds (SG)'),
    ScreenerId('top_mutual_funds_us', 'Top Mutual Funds (US)'),
    ScreenerId(
        'top_options_implied_volatality', 'Top Options - Implied Volatility'),
    ScreenerId('top_options_open_interest', 'Top Options - Open Interest'),
    // ScreenerId('toy_hobby_stores', 'Toy & Hobby Stores'),
    // ScreenerId('toys_games', 'Toys & Games'),
    ScreenerId('trucking', 'Trucking'),
    // ScreenerId('trucks_other_vehicles', 'Trucks & Other Vehicles'),
    // ScreenerId('undervalued_growth_stocks', 'Undervalued Growth Stocks'),
    // ScreenerId('undervalued_large_caps', 'Undervalued Large Caps'),
    // ScreenerId('utilities', 'Utilities'),
    ScreenerId('waste_management', 'Waste Management'),
    // ScreenerId('water_utilities', 'Water Utilities'),
    // ScreenerId('wireless_communications', 'Wireless Communications'),
  ];

  */

  /*
{
  "chart": {
    "result": [
      {
        "meta": {
          "currency": "USD",
          "symbol": "^IXIC",
          "exchangeName": "NIM",
          "fullExchangeName": "Nasdaq GIDS",
          "instrumentType": "INDEX",
          "firstTradeDate": 34612200,
          "regularMarketTime": 1740176159,
          "hasPrePostMarketData": false,
          "gmtoffset": -18000,
          "timezone": "EST",
          "exchangeTimezoneName": "America/New_York",
          "regularMarketPrice": 19524.006,
          "fiftyTwoWeekHigh": 20204.58,
          "fiftyTwoWeekLow": 15222.78,
          "regularMarketDayHigh": 20016.662,
          "regularMarketDayLow": 19510.908,
          "regularMarketVolume": 7873054000,
          "longName": "NASDAQ Composite",
          "shortName": "NASDAQ Composite",
          "chartPreviousClose": 19310.79,
          "priceHint": 2,
          "currentTradingPeriod": {
            "pre": {
              "timezone": "EST",
              "end": 1740148200,
              "start": 1740128400,
              "gmtoffset": -18000
            },
            "regular": {
              "timezone": "EST",
              "end": 1740171600,
              "start": 1740148200,
              "gmtoffset": -18000
            },
            "post": {
              "timezone": "EST",
              "end": 1740186000,
              "start": 1740171600,
              "gmtoffset": -18000
            }
          },
          "dataGranularity": "1d",
          "range": "ytd",
          "validRanges": [
            "1d",
            "5d",
            "1mo",
            "3mo",
            "6mo",
            "1y",
            "2y",
            "5y",
            "10y",
            "ytd",
            "max"
          ]
        },
        "timestamp": [
          1735828200,
          1735914600,
          1736173800,
          1736260200,
          1736346600,
          1736519400,
          1736778600,
          1736865000,
          1736951400,
          1737037800,
          1737124200,
          1737469800,
          1737556200,
          1737642600,
          1737729000,
          1737988200,
          1738074600,
          1738161000,
          1738247400,
          1738333800,
          1738593000,
          1738679400,
          1738765800,
          1738852200,
          1738938600,
          1739197800,
          1739284200,
          1739370600,
          1739457000,
          1739543400,
          1739889000,
          1739975400,
          1740061800,
          1740176159
        ],
        "indicators": {
          "quote": [
            {
              "high": [
                19517.869140625,
                19638.66015625,
                20007.94921875,
                19940.2109375,
                19544.509765625,
                19315.109375,
                19099.970703125,
                19273.140625,
                19548.900390625,
                19579.849609375,
                19709.640625,
                19789.630859375,
                20068.51953125,
                20053.6796875,
                20118.609375,
                19514.349609375,
                19759.4296875,
                19699.8203125,
                19785.7890625,
                19969.169921875,
                19502.130859375,
                19666.439453125,
                19696.939453125,
                19793.359375,
                19862.5390625,
                19772.0390625,
                19731.9296875,
                19682.509765625,
                19952.169921875,
                20045.759765625,
                20110.119140625,
                20099.390625,
                20041.150390625,
                20016.662109375
              ],
              "open": [
                19403.900390625,
                19395.509765625,
                19851.990234375,
                19938.080078125,
                19469.369140625,
                19312.259765625,
                18903.66015625,
                19207.75,
                19350.310546875,
                19573.869140625,
                19655.55078125,
                19734.390625,
                19903.05078125,
                19906.990234375,
                20087.109375,
                19234.0390625,
                19418.220703125,
                19695.6796875,
                19697.529296875,
                19832.330078125,
                19215.380859375,
                19422.169921875,
                19533.05078125,
                19725.830078125,
                19774.869140625,
                19668.1796875,
                19602.109375,
                19436.509765625,
                19696.919921875,
                19956.8203125,
                20090.55078125,
                19994.5,
                20029.189453125,
                20006.69921875
              ],
              "low": [
                19117.58984375,
                19379.5703125,
                19785.0,
                19421.01953125,
                19308.5390625,
                19018.75,
                18831.91015625,
                18926.599609375,
                19299.3203125,
                19335.6796875,
                19543.3203125,
                19551.169921875,
                19903.05078125,
                19892.55078125,
                19897.130859375,
                19204.94921875,
                19294.619140625,
                19479.509765625,
                19483.830078125,
                19575.2109375,
                19141.150390625,
                19408.1796875,
                19498.900390625,
                19654.109375,
                19489.359375,
                19650.7890625,
                19579.76953125,
                19415.48046875,
                19675.869140625,
                19932.150390625,
                19909.740234375,
                19928.890625,
                19795.01953125,
                19510.908203125
              ],
              "close": [
                19280.7890625,
                19621.6796875,
                19864.98046875,
                19489.6796875,
                19478.880859375,
                19161.630859375,
                19088.099609375,
                19044.390625,
                19511.23046875,
                19338.2890625,
                19630.19921875,
                19756.779296875,
                20009.33984375,
                20053.6796875,
                19954.30078125,
                19341.830078125,
                19733.58984375,
                19632.3203125,
                19681.75,
                19627.439453125,
                19391.9609375,
                19654.01953125,
                19692.330078125,
                19791.990234375,
                19523.400390625,
                19714.26953125,
                19643.859375,
                19649.94921875,
                19945.640625,
                20026.76953125,
                20041.259765625,
                20056.25,
                19962.359375,
                19524.005859375
              ],
              "volume": [
                8737550000,
                8214050000,
                9586840000,
                13371130000,
                8851720000,
                8608880000,
                7830760000,
                7168110000,
                7260250000,
                7085990000,
                7996360000,
                8015780000,
                7219060000,
                6837700000,
                7708150000,
                8870200000,
                7121740000,
                6497710000,
                6679500000,
                7947370000,
                8272460000,
                6477050000,
                6712220000,
                6642100000,
                7748940000,
                9535440000,
                9269380000,
                7946550000,
                8414510000,
                7995720000,
                8683170000,
                8171530000,
                7329270000,
                7873054000
              ]
            }
          ],
          "adjclose": [
            {
              "adjclose": [
                19280.7890625,
                19621.6796875,
                19864.98046875,
                19489.6796875,
                19478.880859375,
                19161.630859375,
                19088.099609375,
                19044.390625,
                19511.23046875,
                19338.2890625,
                19630.19921875,
                19756.779296875,
                20009.33984375,
                20053.6796875,
                19954.30078125,
                19341.830078125,
                19733.58984375,
                19632.3203125,
                19681.75,
                19627.439453125,
                19391.9609375,
                19654.01953125,
                19692.330078125,
                19791.990234375,
                19523.400390625,
                19714.26953125,
                19643.859375,
                19649.94921875,
                19945.640625,
                20026.76953125,
                20041.259765625,
                20056.25,
                19962.359375,
                19524.005859375
              ]
            }
          ]
        }
      }
    ],
    "error": null
  }
}  */
  Future<dynamic> getMarketIndexHistoricals(
      {String symbol = "^GSP",
      String range = "ytd", // 1y
      String interval = "1d"}) async {
    var url =
        "https://query2.finance.yahoo.com/v8/finance/chart/${Uri.encodeFull(symbol)}?events=capitalGain%7Cdiv%7Csplit&formatted=true&includeAdjustedClose=true&interval=$interval&range=$range&symbol=${Uri.encodeFull(symbol)}&userYfid=true&lang=en-US&region=US";
    final cacheKey = 'marketIndexHistoricals_${symbol}_${range}_$interval';
    try {
      final entryJson = await getCachedJson(
        url,
        cacheKey: cacheKey,
        ttl: const Duration(hours: 4),
      );
      final chart = entryJson is Map ? entryJson['chart'] : null;
      final result = chart is Map ? chart['result'] : null;
      final hasData = result is List &&
          result.isNotEmpty &&
          result.first is Map &&
          result.first['timestamp'] is List &&
          (result.first['timestamp'] as List).isNotEmpty;
      debugPrint(
          'Yahoo benchmark $symbol $range/$interval: ${hasData ? "received ${(result.first["timestamp"] as List).length} points" : "empty or invalid response"}');
      return entryJson;
    } catch (error, stackTrace) {
      debugPrint('Yahoo benchmark $symbol $range/$interval failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      return <String, dynamic>{};
    }
  }

  Future<dynamic> getESGScores(String symbol) async {
    var url =
        "https://query2.finance.yahoo.com/v10/finance/quoteSummary/${Uri.encodeFull(symbol)}?modules=esgScores";
    var responseJson = await getCachedJson(url,
        cacheKey: 'esgScores_$symbol', ttl: const Duration(days: 30));
    return responseJson;
  }

  Future<dynamic> getAssetProfile(String symbol) async {
    var url =
        "https://query2.finance.yahoo.com/v10/finance/quoteSummary/${Uri.encodeFull(symbol)}?modules=assetProfile";
    var responseJson = await getCachedJson(url,
        cacheKey: 'assetProfile_$symbol', ttl: const Duration(days: 30));
    return responseJson;
  }

  Future<dynamic> getOptionChain(String symbol, {int? date}) async {
    var url =
        "https://query2.finance.yahoo.com/v7/finance/options/${Uri.encodeFull(symbol)}?formatted=true&lang=en-US&region=US&corsDomain=finance.yahoo.com";
    if (date != null) {
      url += "&date=$date";
    }
    var responseJson = await getJson(url);

    if (responseJson['optionChain'] == null ||
        responseJson['optionChain']['result'] == null ||
        (responseJson['optionChain']['result'] as List).isEmpty) {
      return {};
    }

    var result = responseJson['optionChain']['result'][0];

    // return responseJson;
    return {
      'expirationDates': (result['expirationDates'] as List?)
              ?.map((ts) =>
                  DateTime.fromMillisecondsSinceEpoch((ts as int) * 1000))
              .toList() ??
          [],
      'hasMiniOptions': result['hasMiniOptions'],
      'quote': result['quote'],
      'options': (result['options'] as List?)?.map((opt) {
            var optMap = Map<String, dynamic>.from(opt);

            Map<String, dynamic> cleanContract(Map<String, dynamic> contract) {
              var cleaned = <String, dynamic>{};
              contract.forEach((key, value) {
                if (value is Map && value.containsKey('raw')) {
                  cleaned[key] = value['raw'];
                } else {
                  cleaned[key] = value;
                }
              });

              if (cleaned['expiration'] is int) {
                cleaned['expiration'] = DateTime.fromMillisecondsSinceEpoch(
                    cleaned['expiration'] * 1000);
              }
              if (cleaned['lastTradeDate'] is int) {
                cleaned['lastTradeDate'] = DateTime.fromMillisecondsSinceEpoch(
                    cleaned['lastTradeDate'] * 1000);
              }
              return cleaned;
            }

            if (optMap['calls'] != null) {
              optMap['calls'] = (optMap['calls'] as List)
                  .map((c) => cleanContract(Map<String, dynamic>.from(c)))
                  .toList();
            }
            if (optMap['puts'] != null) {
              optMap['puts'] = (optMap['puts'] as List)
                  .map((p) => cleanContract(Map<String, dynamic>.from(p)))
                  .toList();
            }
            if (optMap['expirationDate'] != null) {
              optMap['expirationDate'] = DateTime.fromMillisecondsSinceEpoch(
                  optMap['expirationDate'] * 1000);
            }
            return optMap;
          }).toList() ??
          [],
      'strikes': result['strikes'] ?? [],
      'underlyingSymbol': result['underlyingSymbol'],
      'lastUpdated': DateTime.now().millisecondsSinceEpoch,
    };
  }

  /// Fetch stock screener results from Yahoo Finance predefined screeners
  ///
  /// Uses Yahoo Finance's public API to retrieve stocks matching preset screening criteria.
  /// Available screeners include day gainers/losers, most actives, growth stocks, and more.
  ///
  /// **Parameters:**
  /// - [count]: Number of results to return (default: 25)
  /// - [scrIds]: Screener ID from the [scrIds] list (default: 'most_actives')
  /// - [start]: Starting offset for pagination (default: 0)
  /// - [lang]: Language code (default: 'en-US')
  /// - [region]: Region code (default: 'US')
  /// - [sortField]: Field to sort results by
  /// - [sortType]: Sort direction ('ASC' or 'DESC')
  /// - [formatted]: Whether to return formatted values (default: true)
  /// - [useRecordsResponse]: Use records response format (default: true)
  /// - [betaFeatureFlag]: Enable beta features (default: true)
  ///
  /// **Returns:** JSON response containing screener results with stock data
  ///
  /// **Example:**
  /// ```dart
  /// var results = await yahooService.getStockScreener(
  ///   scrIds: 'day_gainers',
  ///   count: 50,
  /// );
  /// ```
  Future<dynamic> getStockScreener({
    int count = 25,
    String scrIds = 'most_actives',
    int start = 0,
    String lang = 'en-US',
    String region = 'US',
    String sortField = '',
    String sortType = '',
    bool formatted = true,
    bool useRecordsResponse = true,
    bool betaFeatureFlag = true,
  }) async {
    final url = Uri.parse(
        'https://query2.finance.yahoo.com/v1/finance/screener/predefined/saved'
        '?count=$count'
        '&formatted=$formatted'
        '&scrIds=$scrIds'
        '&sortField=$sortField'
        '&sortType=$sortType'
        '&start=$start'
        '&useRecordsResponse=$useRecordsResponse'
        '&betaFeatureFlag=$betaFeatureFlag'
        '&lang=$lang'
        '&region=$region');
    var responseJson = await getJson(url.toString());
    return responseJson;
  }

  Future<dynamic> getCachedJson(String url,
      {required String cacheKey,
      Duration ttl = const Duration(days: 7)}) async {
    final docRef =
        FirebaseFirestore.instance.collection('yahoo_data').doc(cacheKey);

    try {
      final docSnapshot = await docRef.get();
      if (docSnapshot.exists) {
        final data = docSnapshot.data();
        if (data != null &&
            data.containsKey('lastUpdated') &&
            data['lastUpdated'] != null) {
          final lastUpdated = (data['lastUpdated'] as Timestamp).toDate();
          if (DateTime.now().difference(lastUpdated) < ttl &&
              data['data'] != null) {
            debugPrint('Yahoo cache hit: $cacheKey');
            return data['data'];
          }
        }
      }
    } catch (e) {
      debugPrint("Error reading cache for $cacheKey: $e");
    }

    try {
      final responseJson = await getJson(url);
      if (responseJson != null) {
        await _writeCache(docRef, cacheKey, responseJson);
      }
      return responseJson;
    } catch (e) {
      if (e.toString().contains('Failed to load data: 401')) {
        // Invalidate crumb and retry once
        _crumb = null;
        debugPrint("Retrying after invalidating crumb for $cacheKey");
        final responseJson = await getJson(url);
        await _writeCache(docRef, cacheKey, responseJson,
            suffix: 'after retry');
        return responseJson;
      } else if (e.toString().contains('Failed to load data: 404')) {
        // Return empty data for 404 errors
        debugPrint("Received 404 for $cacheKey, returning empty data.");
        await _writeCache(docRef, cacheKey, {}, suffix: 'after 404');
        return {};
      }
      rethrow;
    }
  }

  Future<void> _writeCache(DocumentReference<Map<String, dynamic>> docRef,
      String cacheKey, dynamic responseJson,
      {String? suffix}) async {
    // Shared Yahoo cache documents in Firestore require authentication per security rules.
    if (auth.currentUser == null) {
      return;
    }
    try {
      await docRef.set({
        'data': responseJson,
        'lastUpdated': Timestamp.now(),
      });
      debugPrint(
          'Yahoo cache written: yahoo_data/$cacheKey${suffix == null ? '' : ' ($suffix)'}');
    } catch (error, stackTrace) {
      debugPrint(
          'Error writing Yahoo cache yahoo_data/$cacheKey${suffix == null ? '' : ' ($suffix)'} as ${auth.currentUser?.uid ?? 'unauthenticated'}: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  /// Yahoo Finance doesn't send CORS headers, so browsers can't call it
  /// directly. On web, requests go through this Cloud Function, which
  /// forwards them server-side (including Yahoo's cookie/crumb session).
  static const String _corsProxyBase =
      'https://us-central1-realizealpha.cloudfunctions.net/yahooProxy';

  Future<dynamic> _getJsonViaProxy(String url) async {
    final proxied = '$_corsProxyBase?url=${Uri.encodeComponent(url)}';
    Stopwatch stopwatch = Stopwatch()..start();

    // The proxy requires a signed-in Firebase user (anonymous is fine) so
    // third parties can't burn the market-data API credits behind it.
    if (auth.currentUser == null) {
      try {
        await auth.signInAnonymously();
      } catch (e) {
        debugPrint('Could not establish a session for the proxy: $e');
      }
    }
    final idToken = await auth.currentUser?.getIdToken();

    final response = await httpClient.get(Uri.parse(proxied), headers: {
      if (idToken != null) 'Authorization': 'Bearer $idToken',
    });
    debugPrint(
        "${(response.body.length / 1000)}K in ${stopwatch.elapsed.inMilliseconds}ms (proxy) $url");
    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    }
    debugPrint("Yahoo proxy error: ${response.statusCode} ${response.body}");
    throw Exception("Failed to load data: ${response.statusCode}");
  }

  Future<dynamic> getJson(String url) async {
    if (kIsWeb) {
      return _getJsonViaProxy(url);
    }

    String requestUrl = url;
    if (_crumb == null) {
      await _fetchCrumb();
    }

    if (_crumb != null) {
      if (requestUrl.contains('?')) {
        if (!requestUrl.contains('crumb=')) {
          requestUrl += '&crumb=$_crumb';
        }
      } else {
        requestUrl += '?crumb=$_crumb';
      }
    }

    // debugPrint(url);
    Stopwatch stopwatch = Stopwatch();
    stopwatch.start();
    // String responseStr = await httpClient.read(Uri.parse(url));
    var uri = Uri.parse(requestUrl);
    var headers = {
      'User-Agent':
          'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/133.0.0.0 Safari/537.36',
      'Accept': '*/*',
      'Referer': 'https://finance.yahoo.com/',
      'Origin': 'https://finance.yahoo.com',
    };
    if (_cookie != null) {
      headers['Cookie'] = _cookie!;
    }

    var response = await httpClient.get(uri, headers: headers);

    // Retry once if unauthorized (unless feature-access 401 is on cooldown)
    if (response.statusCode == 401) {
      final isFeatureBlocked = response.body
          .contains('User is unable to access this feature');
      final now = DateTime.now();
      final inCooldown = _unauthorizedCooldownUntil != null &&
          now.isBefore(_unauthorizedCooldownUntil!);
      if (!isFeatureBlocked && !inCooldown) {
        debugPrint("Yahoo API 401, clearing session and retrying...");
        _crumb = null;
        _cookie = null;
        await _fetchCrumb();

        // Re-prepare request with potential new session
        var retryHeaders = {
          'User-Agent':
              'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/133.0.0.0 Safari/537.36',
          'Accept': '*/*',
          'Referer': 'https://finance.yahoo.com/',
          'Origin': 'https://finance.yahoo.com',
        };
        if (_cookie != null) {
          retryHeaders['Cookie'] = _cookie!;
        }

        var retryUrl = url; // Use original URL
        if (_crumb != null) {
          if (retryUrl.contains('?')) {
            if (!retryUrl.contains('crumb=')) {
              retryUrl += '&crumb=$_crumb';
            }
          } else {
            retryUrl += '?crumb=$_crumb';
          }
        }

        response =
            await httpClient.get(Uri.parse(retryUrl), headers: retryHeaders);
        if (response.statusCode == 401) {
          _unauthorizedCooldownUntil =
              DateTime.now().add(_unauthorizedCooldown);
        }
      } else if (isFeatureBlocked) {
        _unauthorizedCooldownUntil = DateTime.now().add(_unauthorizedCooldown);
      }
    }

    debugPrint(
        "${(response.body.length / 1000)}K in ${stopwatch.elapsed.inMilliseconds}ms $requestUrl");

    if (response.statusCode == 200) {
      dynamic responseJson = jsonDecode(response.body);
      return responseJson;
    } else {
      debugPrint("Yahoo API Error: ${response.statusCode} ${response.body}");
      throw Exception("Failed to load data: ${response.statusCode}");
    }
  }

  Future<void> _fetchCrumb() {
    // Browsers can't set the Cookie/User-Agent headers this flow needs and
    // the endpoints are CORS-blocked; web requests use the proxy instead.
    if (kIsWeb) return Future.value();
    final existing = _crumbFetchFuture;
    if (existing != null) return existing;
    final future = _doFetchCrumb().whenComplete(() {
      _crumbFetchFuture = null;
    });
    _crumbFetchFuture = future;
    return future;
  }

  Future<void> _doFetchCrumb() async {
    try {
      // 1. Get Cookie from fc.yahoo.com
      final response1 = await httpClient.get(
        Uri.parse('https://fc.yahoo.com'),
        headers: {
          'User-Agent':
              'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/133.0.0.0 Safari/537.36',
          'Accept':
              'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,image/apng,*/*;q=0.8',
        },
      );

      _updateCookie(response1);

      // Fallback to finance.yahoo.com if no cookie
      if (_cookie == null) {
        debugPrint("No cookie from fc.yahoo.com, trying finance.yahoo.com...");
        final responseHome = await httpClient.get(
          Uri.parse('https://finance.yahoo.com'),
          headers: {
            'User-Agent':
                'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/133.0.0.0 Safari/537.36',
            'Accept':
                'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,image/apng,*/*;q=0.8',
          },
        );
        _updateCookie(responseHome);
      }

      if (_cookie != null) {
        // 2. Get Crumb
        final response2 = await httpClient.get(
          Uri.parse('https://query2.finance.yahoo.com/v1/test/getcrumb'),
          headers: {
            'Cookie': _cookie!,
            'User-Agent':
                'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/133.0.0.0 Safari/537.36',
          },
        );

        if (response2.statusCode == 200) {
          _crumb = response2.body;
          debugPrint('Yahoo Crumb fetched: $_crumb');
        } else {
          debugPrint('Failed to fetch Yahoo crumb: ${response2.statusCode}');
          _crumb = null;
        }
      } else {
        debugPrint('Failed to obtain Yahoo cookie');
      }
    } catch (e) {
      debugPrint('Error fetching Yahoo crumb: $e');
    }
  }

  void _updateCookie(http.Response response) {
    String? rawCookie = response.headers['set-cookie'];
    if (rawCookie != null) {
      // Extract only the key=value pairs, ignoring attributes like Path, Domain, etc.
      // and join them with semicolons for the Cookie header.
      _cookie =
          rawCookie.split(',').map((c) => c.split(';').first.trim()).join('; ');
      debugPrint('Yahoo Cookie updated');
    }
  }

  /// Fetch institutional ownership for a given symbol
  Future<InstitutionalOwnership?> getInstitutionalOwnership(
      String symbol) async {
    try {
      final url =
          "https://query2.finance.yahoo.com/v10/finance/quoteSummary/${Uri.encodeFull(symbol)}?modules=institutionOwnership,majorHoldersBreakdown";
      final jsonResponse = await getCachedJson(url,
          cacheKey: 'institutionalOwnership_$symbol',
          ttl: const Duration(days: 7));

      if (jsonResponse['quoteSummary'] != null &&
          jsonResponse['quoteSummary']['result'] != null) {
        final result = (jsonResponse['quoteSummary']['result'] as List);
        if (result.isNotEmpty) {
          final data = result[0];
          final holdersList = data['institutionOwnership']?['ownershipList'];
          final breakdown = data['majorHoldersBreakdown'];

          double? percentageHeld;
          double? floatPercentageHeld;
          double? insidersPercentageHeld;
          int? institutionCount;

          if (breakdown != null) {
            if (breakdown['institutionsPercentHeld'] != null) {
              percentageHeld =
                  (breakdown['institutionsPercentHeld']['raw'] as num?)
                      ?.toDouble();
            }
            if (breakdown['institutionsFloatPercentHeld'] != null) {
              floatPercentageHeld =
                  (breakdown['institutionsFloatPercentHeld']['raw'] as num?)
                      ?.toDouble();
            }
            if (breakdown['insidersPercentHeld'] != null) {
              insidersPercentageHeld =
                  (breakdown['insidersPercentHeld']['raw'] as num?)?.toDouble();
            }
            if (breakdown['institutionsCount'] != null) {
              institutionCount =
                  (breakdown['institutionsCount']['raw'] as num?)?.toInt();
            }
          }

          List<InstitutionalHolder> topHolders = [];
          if (holdersList != null) {
            topHolders = (holdersList as List).map((h) {
              return InstitutionalHolder(
                name: h['organization'] ?? 'Unknown',
                sharesHeld: (h['position']?['raw'] as num?)?.toDouble() ?? 0,
                change: null, // Change not provided in this module
                percentageChange: (h['pctHeld']?['raw'] as num?)?.toDouble(),
                dateReported: h['reportDate']?['fmt'] != null
                    ? DateTime.tryParse(h['reportDate']['fmt'])
                    : (h['reportDate']?['raw'] != null
                        ? DateTime.fromMillisecondsSinceEpoch(
                            h['reportDate']['raw'] * 1000)
                        : null),
              );
            }).toList();
          }

          return InstitutionalOwnership(
            symbol: symbol,
            percentageHeld: percentageHeld,
            floatPercentageHeld: floatPercentageHeld,
            insidersPercentageHeld: insidersPercentageHeld,
            institutionCount: institutionCount,
            topHolders: topHolders,
          );
        }
      }
    } catch (e) {
      debugPrint('Error fetching institutional ownership: $e');
    }
    return null;
  }

  /// Fetch insider transactions for a given symbol
  Future<List<InsiderTransaction>> getInsiderTransactions(String symbol) async {
    try {
      final url =
          "https://query2.finance.yahoo.com/v10/finance/quoteSummary/${Uri.encodeFull(symbol)}?modules=insiderTransactions";
      final jsonResponse = await getCachedJson(url,
          cacheKey: 'insiderTransactions_$symbol',
          ttl: const Duration(days: 1));

      if (jsonResponse['quoteSummary'] != null &&
          jsonResponse['quoteSummary']['result'] != null) {
        final result = jsonResponse['quoteSummary']['result'];
        if ((result as List).isNotEmpty) {
          final insiderTransactions =
              result[0]['insiderTransactions']['transactions'];
          if (insiderTransactions != null) {
            return (insiderTransactions as List)
                .map((e) => InsiderTransaction.fromJson(e))
                .toList();
          }
        }
      }
    } catch (e) {
      debugPrint('Error fetching insider transactions: $e');
    }
    return [];
  }

  /// Fetch quote for a given symbol
  Future<Quote> getQuote(String symbol) async {
    // https://query2.finance.yahoo.com/v7/finance/quote?symbols=AAPL
    var url =
        'https://query2.finance.yahoo.com/v7/finance/quote?symbols=$symbol';
    var json = await getJson(url);
    if (json['quoteResponse'] != null &&
        json['quoteResponse']['result'] != null &&
        (json['quoteResponse']['result'] as List).isNotEmpty) {
      var result = json['quoteResponse']['result'][0];
      // Map Yahoo result to Quote
      return Quote(
          symbol: result['symbol'],
          askPrice: (result['ask'] as num?)?.toDouble(),
          askSize: (result['askSize'] as num?)?.toInt() ?? 0,
          bidPrice: (result['bid'] as num?)?.toDouble(),
          bidSize: (result['bidSize'] as num?)?.toInt() ?? 0,
          lastTradePrice: (result['regularMarketPrice'] as num?)?.toDouble() ??
              (result['regularMarketPrice'] as num?)?.toDouble() ??
              0.0,
          previousClose:
              (result['regularMarketPreviousClose'] as num?)?.toDouble() ??
                  (result['regularMarketPrice'] as num?)?.toDouble() ??
                  0.0,
          adjustedPreviousClose:
              (result['regularMarketPreviousClose'] as num?)?.toDouble() ??
                  (result['regularMarketPrice'] as num?)?.toDouble() ??
                  0.0,
          previousCloseDate: null,
          tradingHalted: false,
          hasTraded: true,
          lastTradePriceSource: 'yahoo',
          updatedAt: DateTime.now(),
          instrument: 'https://api.robinhood.com/instruments/$symbol/', // Dummy
          instrumentId: symbol // Dummy
          );
    }
    throw Exception('Quote not found for $symbol');
  }

  /// Fetch quotes for multiple symbols using Yahoo Finance
  Future<List<Quote>> getQuotesByIds(List<String> symbols) async {
    if (symbols.isEmpty) return [];
    final symbolsStr = symbols.join(',');
    final url =
        'https://query2.finance.yahoo.com/v7/finance/quote?symbols=$symbolsStr';
    final json = await getJson(url);
    if (json['quoteResponse'] != null &&
        json['quoteResponse']['result'] != null) {
      final results = json['quoteResponse']['result'] as List;
      return results.map((result) {
        final symbol = result['symbol'];
        return Quote(
            symbol: symbol,
            askPrice: (result['ask'] as num?)?.toDouble() ?? 0.0,
            askSize: (result['askSize'] as num?)?.toInt() ?? 0,
            bidPrice: (result['bid'] as num?)?.toDouble() ?? 0.0,
            bidSize: (result['bidSize'] as num?)?.toInt() ?? 0,
            lastTradePrice:
                (result['regularMarketPrice'] as num?)?.toDouble() ??
                    (result['regularMarketPrice'] as num?)?.toDouble() ??
                    0.0,
            previousClose:
                (result['regularMarketPreviousClose'] as num?)?.toDouble() ??
                    (result['regularMarketPrice'] as num?)?.toDouble() ??
                    0.0,
            adjustedPreviousClose:
                (result['regularMarketPreviousClose'] as num?)?.toDouble() ??
                    (result['regularMarketPrice'] as num?)?.toDouble() ??
                    0.0,
            previousCloseDate: null,
            tradingHalted: false,
            hasTraded: true,
            lastTradePriceSource: 'yahoo',
            updatedAt: DateTime.now(),
            instrument:
                'https://api.robinhood.com/instruments/$symbol/', // Dummy
            instrumentId: symbol // Dummy
            );
      }).toList();
    }
    return [];
  }

  /// Convert Yahoo Quote result to Robinhood-style Instrument
  Future<List<Instrument>> getInstruments(List<String> symbols) async {
    if (symbols.isEmpty) return [];
    final symbolsStr = symbols.join(',');
    final url =
        'https://query2.finance.yahoo.com/v7/finance/quote?symbols=$symbolsStr';
    final json = await getJson(url);
    if (json['quoteResponse'] != null &&
        json['quoteResponse']['result'] != null) {
      final results = json['quoteResponse']['result'] as List;
      return results.map((result) {
        final symbol = result['symbol'];
        return Instrument(
          id: symbol,
          url: 'https://api.robinhood.com/instruments/$symbol/',
          quote: 'https://api.robinhood.com/quotes/$symbol/',
          fundamentals: 'https://api.robinhood.com/fundamentals/$symbol/',
          splits: 'https://api.robinhood.com/instruments/$symbol/splits/',
          state: 'active',
          market: 'https://api.robinhood.com/markets/XNAS/', // dummy
          simpleName: result['shortName'] ?? result['longName'],
          name: result['longName'] ?? result['shortName'] ?? symbol,
          tradeable: true,
          tradability: 'tradable',
          symbol: symbol,
          bloombergUnique: '',
          marginInitialRatio: 0.5,
          maintenanceRatio: 0.25,
          country: result['region'] ?? 'US',
          dayTradeRatio: 0.25,
          listDate: null,
          minTickSize: null,
          type: (result['quoteType'] == 'ETF' ||
                  result['quoteType'] == 'MUTUALFUND')
              ? 'etp'
              : 'stock',
          tradeableChainId: null,
          rhsTradability: 'tradable',
          fractionalTradability: 'tradable',
          defaultCollarFraction: 0.05,
          ipoAccessStatus: null,
          ipoAccessCobDeadline: null,
          ipoAllocatedPrice: null,
          ipoCustomersReceived: null,
          ipoCustomersRequested: null,
          ipoDate: null,
          ipoS1Url: null,
          ipoRoadshowUrl: null,
          isSpac: false,
          isTest: false,
          ipoAccessSupportsDsp: false,
          dateCreated: DateTime.now(),
        );
      }).toList();
    }
    return [];
  }

  /// Convert Yahoo Quote result to Robinhood-style Fundamentals
  Future<List<Fundamentals>> getFundamentals(List<String> symbols) async {
    if (symbols.isEmpty) return [];
    final symbolsStr = symbols.join(',');
    final url =
        'https://query2.finance.yahoo.com/v7/finance/quote?symbols=$symbolsStr';
    final json = await getJson(url);
    if (json['quoteResponse'] != null &&
        json['quoteResponse']['result'] != null) {
      final results = json['quoteResponse']['result'] as List;
      final assetProfiles = <String, Map<String, dynamic>>{};
      await Future.wait(results.map((result) async {
        final symbol = result['symbol']?.toString();
        if (symbol == null || symbol.isEmpty) return;
        try {
          final response = await getAssetProfile(symbol);
          final profileResults = response['quoteSummary']?['result'] as List?;
          final profile = profileResults?.isNotEmpty == true
              ? profileResults!.first['assetProfile']
              : null;
          if (profile is Map) {
            assetProfiles[symbol] = Map<String, dynamic>.from(profile);
          }
        } catch (e) {
          debugPrint('Could not load Yahoo asset profile for $symbol: $e');
        }
      }));

      return results.map((result) {
        final symbol = result['symbol'];
        final profile = assetProfiles[symbol];
        final quoteType = result['quoteType']?.toString().toUpperCase();
        final isFund = quoteType == 'ETF' || quoteType == 'MUTUALFUND';
        final sector = profile?['sector']?.toString().trim();
        final industry = profile?['industry']?.toString().trim();
        return Fundamentals(
          open: (result['regularMarketOpen'] as num?)?.toDouble(),
          high: (result['regularMarketDayHigh'] as num?)?.toDouble(),
          low: (result['regularMarketDayLow'] as num?)?.toDouble(),
          volume: (result['regularMarketVolume'] as num?)?.toDouble(),
          averageVolume:
              (result['averageDailyVolume3Month'] as num?)?.toDouble(),
          high52Weeks: (result['fiftyTwoWeekHigh'] as num?)?.toDouble(),
          low52Weeks: (result['fiftyTwoWeekLow'] as num?)?.toDouble(),
          marketCap: (result['marketCap'] as num?)?.toDouble(),
          dividendYield:
              (result['trailingAnnualDividendYield'] as num?)?.toDouble(),
          peRatio: (result['trailingPE'] as num?)?.toDouble(),
          sharesOutstanding: (result['sharesOutstanding'] as num?)?.toDouble(),
          description: profile?['longBusinessSummary']?.toString() ??
              result['longName'] ??
              '',
          instrument: 'https://api.robinhood.com/instruments/$symbol/',
          ceo: (profile?['companyOfficers'] as List?)?.isNotEmpty == true
              ? profile!['companyOfficers'][0]['name']?.toString() ?? ''
              : '',
          headquartersCity: profile?['city']?.toString() ?? '',
          headquartersState: profile?['state']?.toString() ?? '',
          sector: sector?.isNotEmpty == true
              ? sector!
              : isFund
                  ? 'Fund / ETF'
                  : 'Unclassified',
          industry: industry?.isNotEmpty == true
              ? industry!
              : isFund
                  ? result['longName']?.toString() ?? 'Exchange-Traded Fund'
                  : 'Unclassified',
          numEmployees: (profile?['fullTimeEmployees'] as num?)?.toInt(),
        );
      }).toList();
    }
    return [];
  }

  /// Fetch chart data for a given symbol
  Future<Map<String, dynamic>?> getChartData(
      String symbol, String range, String interval) async {
    // Yahoo Finance uses hyphens for share classes (e.g. BRK.B -> BRK-B)
    final normalizedSymbol = Uri.decodeComponent(symbol);
    final querySymbol = normalizedSymbol.replaceAll('.', '-');
    final encodedSymbol = Uri.encodeComponent(querySymbol);

    final url =
        'https://query2.finance.yahoo.com/v8/finance/chart/$encodedSymbol?range=$range&interval=$interval';
    final json = await getJson(url);

    if (json['chart'] != null &&
        json['chart']['result'] != null &&
        (json['chart']['result'] as List).isNotEmpty) {
      return json['chart']['result'][0] as Map<String, dynamic>;
    }
    return null;
  }

  /// Fetch historicals for a given symbol
  Future<List<InstrumentHistorical>> getHistoricals(
      String symbol, String range, String interval) async {
    // https://query2.finance.yahoo.com/v8/finance/chart/AAPL?range=1d&interval=5m
    final res = await getChartData(symbol, range, interval);
    List<InstrumentHistorical> candles = [];
    if (res != null) {
      var timestamp = res['timestamp'] as List<dynamic>?;
      var indicators = res['indicators'];
      var quote = indicators['quote'][0];

      if (timestamp != null) {
        for (int i = 0; i < timestamp.length; i++) {
          if (quote['open'][i] == null) continue;
          candles.add(InstrumentHistorical(
              DateTime.fromMillisecondsSinceEpoch(timestamp[i] * 1000),
              (quote['open'][i] as num?)?.toDouble(),
              (quote['close'][i] as num?)?.toDouble(),
              (quote['high'][i] as num?)?.toDouble(),
              (quote['low'][i] as num?)?.toDouble(),
              (quote['volume'][i] as num?)?.toInt() ?? 0,
              'reg',
              false));
        }
      }
    }
    return candles;
  }

  /// Search for symbols using Yahoo Finance Search
  Future<List<Map<String, dynamic>>> search(String query) async {
    try {
      final url =
          "https://query2.finance.yahoo.com/v1/finance/search?q=${Uri.encodeComponent(query)}";
      dynamic data;
      if (kIsWeb) {
        data = await _getJsonViaProxy(url);
      } else {
        final response = await httpClient.get(Uri.parse(url), headers: {
          'User-Agent':
              'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/91.0.4472.124 Safari/537.36'
        });
        if (response.statusCode != 200) {
          return [];
        }
        data = jsonDecode(response.body);
      }
      final List quotes = data['quotes'] ?? [];
      return quotes.map((q) {
        return {
          "symbol": q['symbol'],
          "name": q['longname'] ?? q['shortname'],
          "simple_name": q['shortname'],
          "description": q['longname'],
          "assetType": q['typeDisp'],
          "exchange": q['exchDisp'],
          "type": q['quoteType'],
        };
      }).toList();
    } catch (e) {
      debugPrint('Error searching Yahoo Finance: $e');
    }
    return [];
  }

  /// Fetch movers (gainers/losers) using Yahoo Finance
  Future<List<Map<String, dynamic>>> getMovers(
      {String direction = 'up'}) async {
    final screenerId = direction == 'up' ? 'day_gainers' : 'day_losers';
    try {
      final response = await getStockScreener(scrIds: screenerId, count: 20);
      final results = response['finance']?['result']?[0]?['records'] ?? [];
      return (results as List).map((q) {
        double? price;
        if (q['regularMarketPrice'] is Map) {
          price = (q['regularMarketPrice']['raw'] as num?)?.toDouble();
        } else {
          price = (q['regularMarketPrice'] as num?)?.toDouble();
        }

        double? changePercent;
        if (q['regularMarketChangePercent'] is Map) {
          changePercent =
              (q['regularMarketChangePercent']['raw'] as num?)?.toDouble();
        } else {
          changePercent = (q['regularMarketChangePercent'] as num?)?.toDouble();
        }

        return {
          "symbol": q['ticker'],
          "name": q['companyName'] ?? q['ticker'] ?? 'Unknown',
          "price": price ?? 0.0,
          "changePercent": changePercent ?? 0.0,
          "description": q['companyName'] ?? q['ticker'] ?? '',
        };
      }).toList();
    } catch (e) {
      debugPrint('Error fetching movers from Yahoo: $e');
    }
    return [];
  }

  static final Map<String, String> customForexPairMap = {};

  static const Map<String, String> _knownCryptoIds = {
    '3d961844-d360-45fc-989b-f6fca761d511': 'BTC-USD',
    '76637d50-c702-4ed1-bcb5-5b0732a81f48': 'ETH-USD',
    '1ef78e1b-049b-4f12-90e5-555dcf2fe204': 'DOGE-USD',
    '2d189ddb-bc0d-4aa4-bd6b-cd72e6679cd0': 'SHIB-USD',
    '2f2b77c4-e426-4271-ae49-18d5cb296d3a': 'BCH-USD',
    '383280b1-ff53-43fc-9c84-f01afd0989cd': 'LTC-USD',
    '7b577ce3-489d-4269-9408-796a0d1abb3a': 'ETC-USD',
    '0cdc8c93-fbda-462f-94b7-26353d87a009': 'SOL-USD',
    'f62a25b6-31c0-4c92-846d-3c8105627b62': 'AVAX-USD',
    '7a04fe7a-e3a8-4a07-8c35-d0fec9f35569': 'XLM-USD',
    '3a3d9131-b627-4782-95e6-aeb874558e99': 'USDC-USD',
    '33316259-af8c-4f31-86a4-c5c07e12d625': 'UNI-USD',
    '884fd5dd-726a-4104-92c2-6d751f857827': 'AAVE-USD',
    '6b7f1ac0-79d2-4dd1-b227-d98b7474715b': 'XRP-USD',
    'f5cd90c4-6058-4e2c-909d-2fe46bb80caf': 'ADA-USD',
    'b8b501ae-e6d2-474c-8595-5049ff23d9f6': 'AVAX-USD',
    '84e52b1d-3ca7-48ff-829a-b40e8b719810': 'FIL-USD',
    '44749fb6-41c3-4004-bf51-f0d0b365648f': 'BAL-USD',
    '07244e5a-8953-4079-bae2-165e5e02c1cf': 'ALGO-USD',
    'd75687f0-37f4-4fb3-b6f3-cae06e041054': 'GRT-USD',
    '3e5aaf7a-caa6-470e-932d-9cf264ffb19a': 'BAT-USD',
    '2ffea689-6b72-423f-b487-06743f6164fd': 'HNT-USD',
    '1769041a-7607-4c0d-9fbb-4acbe93ee915': 'APE-USD',
    'ba7fe1e3-f5c7-4ca2-9645-09942d494f45': 'ENJ-USD',
    'c59484ee-cff5-4e95-943e-5e6290e7082c': 'RUNE-USD',
    '5257b7e3-b31e-4f7c-b3fc-3cbe16e1bd93': 'WBTC-USD',
    '9b3f12e8-b3ed-48db-bce9-78d451019b89': 'TRX-USD',
    'cf673624-5aff-4252-aebb-6a499893d8cb': 'MANA-USD',
    '7a760c7d-490e-4395-a6cf-3c1d5f035a48': 'BNB-USD',
    '56d9b0a5-5b6e-4eb1-bb9d-ab11fadbd389': 'DAI-USD',
    '3f5e8c48-bba6-4f90-9d72-303055315bad': 'ICP-USD',
    'b40857da-99fa-4762-9cd0-cbb960fca571': 'SAND-USD',
  };

  /// Converts any currency pair string or ID into a Yahoo Finance forex/crypto symbol.
  /// e.g. "EUR/USD" -> "EURUSD=X", "forex_eurusd" -> "EURUSD=X", "USDJPY" -> "USDJPY=X",
  /// "BTC-USD" -> "BTC-USD", "3d961844-d360-45fc-989b-f6fca761d511" -> "BTC-USD".
  static String toForexYahooSymbol(String symbolOrPairId) {
    final lowerId = symbolOrPairId.trim().toLowerCase();
    if (customForexPairMap.containsKey(lowerId)) {
      return customForexPairMap[lowerId]!;
    }
    if (_knownCryptoIds.containsKey(lowerId)) {
      return _knownCryptoIds[lowerId]!;
    }

    var s = symbolOrPairId.trim().toUpperCase();
    if (s.startsWith('FOREX_')) {
      s = s.substring(6);
    }

    if (s.endsWith('-USD')) {
      return s;
    }

    const cryptoSymbols = {
      'BTC',
      'ETH',
      'DOGE',
      'SHIB',
      'SOL',
      'ADA',
      'XRP',
      'AVAX',
      'LTC',
      'BCH',
      'LINK',
      'UNI',
      'XLM',
      'ETC',
      'USDC',
      'MATIC',
      'DOT',
      'NEAR'
    };
    if (cryptoSymbols.contains(s)) {
      return '$s-USD';
    }
    for (final c in cryptoSymbols) {
      if (s == '${c}USD') {
        return '$c-USD';
      }
    }

    var clean = s.replaceAll('/', '').replaceAll('-', '').replaceAll('_', '');
    if (clean.endsWith('=X')) {
      return clean;
    }
    if (clean.length == 6) {
      return '$clean=X';
    }
    return symbolOrPairId;
  }

  /// Fetches a live or delayed ForexQuote from Yahoo Finance.
  Future<ForexQuote> getForexQuote(String symbolOrPairId) async {
    final yahooSymbol = toForexYahooSymbol(symbolOrPairId);
    final url =
        'https://query2.finance.yahoo.com/v7/finance/quote?symbols=$yahooSymbol';
    final json = await getJson(url);

    if (json['quoteResponse'] != null &&
        json['quoteResponse']['result'] != null &&
        (json['quoteResponse']['result'] as List).isNotEmpty) {
      final res = json['quoteResponse']['result'][0];
      final markPrice = (res['regularMarketPrice'] as num?)?.toDouble() ?? 0.0;
      final openPrice = (res['regularMarketOpen'] as num?)?.toDouble() ??
          (res['regularMarketPreviousClose'] as num?)?.toDouble() ??
          markPrice;
      final highPrice =
          (res['regularMarketDayHigh'] as num?)?.toDouble() ?? markPrice;
      final lowPrice =
          (res['regularMarketDayLow'] as num?)?.toDouble() ?? markPrice;
      final bidPrice = (res['bid'] as num?)?.toDouble() ?? markPrice;
      final askPrice = (res['ask'] as num?)?.toDouble() ?? markPrice;
      final volume = (res['regularMarketVolume'] as num?)?.toDouble() ?? 0.0;
      final time = res['regularMarketTime'] != null
          ? DateTime.fromMillisecondsSinceEpoch(
              ((res['regularMarketTime'] as num).toInt()) * 1000)
          : DateTime.now();

      final cleanSymbol = yahooSymbol.endsWith('=X')
          ? yahooSymbol.substring(0, yahooSymbol.length - 2)
          : yahooSymbol;

      return ForexQuote(
        askPrice,
        bidPrice,
        markPrice,
        highPrice,
        lowPrice,
        openPrice,
        cleanSymbol,
        symbolOrPairId,
        volume,
        time,
      );
    }
    throw Exception('Forex quote not found for $symbolOrPairId');
  }

  /// Fetches multiple live or delayed ForexQuotes from Yahoo Finance in a batch.
  Future<List<ForexQuote>> getForexQuotesByIds(
      List<String> symbolsOrPairIds) async {
    if (symbolsOrPairIds.isEmpty) return [];
    final yahooMap = <String, String>{};
    for (final s in symbolsOrPairIds) {
      yahooMap[toForexYahooSymbol(s)] = s;
    }
    final yahooSymbolsStr = yahooMap.keys.join(',');
    final url =
        'https://query2.finance.yahoo.com/v7/finance/quote?symbols=$yahooSymbolsStr';
    final json = await getJson(url);

    final quotes = <ForexQuote>[];
    if (json['quoteResponse'] != null &&
        json['quoteResponse']['result'] != null) {
      for (final res in json['quoteResponse']['result']) {
        final sym = (res['symbol'] as String?)?.toUpperCase() ?? '';
        final origId = yahooMap[sym] ?? sym;
        final markPrice =
            (res['regularMarketPrice'] as num?)?.toDouble() ?? 0.0;
        final openPrice = (res['regularMarketOpen'] as num?)?.toDouble() ??
            (res['regularMarketPreviousClose'] as num?)?.toDouble() ??
            markPrice;
        final highPrice =
            (res['regularMarketDayHigh'] as num?)?.toDouble() ?? markPrice;
        final lowPrice =
            (res['regularMarketDayLow'] as num?)?.toDouble() ?? markPrice;
        final bidPrice = (res['bid'] as num?)?.toDouble() ?? markPrice;
        final askPrice = (res['ask'] as num?)?.toDouble() ?? markPrice;
        final volume = (res['regularMarketVolume'] as num?)?.toDouble() ?? 0.0;
        final time = res['regularMarketTime'] != null
            ? DateTime.fromMillisecondsSinceEpoch(
                ((res['regularMarketTime'] as num).toInt()) * 1000)
            : DateTime.now();

        final cleanSymbol =
            sym.endsWith('=X') ? sym.substring(0, sym.length - 2) : sym;

        quotes.add(ForexQuote(
          askPrice,
          bidPrice,
          markPrice,
          highPrice,
          lowPrice,
          openPrice,
          cleanSymbol,
          origId,
          volume,
          time,
        ));
      }
    }
    return quotes;
  }

  /// Fetches live or delayed candlestick historicals for Forex pairs from Yahoo Finance.
  Future<ForexHistoricals> getForexHistoricals(String symbolOrPairId,
      {Bounds chartBoundsFilter = Bounds.t24_7,
      ChartDateSpan chartDateSpanFilter = ChartDateSpan.day}) async {
    final yahooSymbol = toForexYahooSymbol(symbolOrPairId);
    final bounds = convertChartBoundsFilter(chartBoundsFilter);
    final span = convertChartSpanFilter(chartDateSpanFilter);

    // Map span to Yahoo parameters
    String range = '1d';
    String interval = '5m';
    switch (chartDateSpanFilter) {
      case ChartDateSpan.hour:
        range = '1d';
        interval = '2m';
        break;
      case ChartDateSpan.day:
        range = '1d';
        interval = '5m';
        break;
      case ChartDateSpan.week:
        range = '5d';
        interval = '15m';
        break;
      case ChartDateSpan.month:
        range = '1mo';
        interval = '1h';
        break;
      case ChartDateSpan.month_3:
      case ChartDateSpan.rolling_60:
      case ChartDateSpan.rolling_90:
        range = '3mo';
        interval = '1d';
        break;
      case ChartDateSpan.year:
      case ChartDateSpan.ytd:
        range = '1y';
        interval = '1d';
        break;
      case ChartDateSpan.year_2:
        range = '2y';
        interval = '1wk';
        break;
      case ChartDateSpan.year_3:
      case ChartDateSpan.year_5:
      case ChartDateSpan.all:
        range = '5y';
        interval = '1wk';
        break;
      default:
        range = '1d';
        interval = '5m';
        break;
    }

    final candles = await getHistoricals(yahooSymbol, range, interval);

    double? prevClose;
    double? openPrice;
    DateTime? prevCloseTime;
    DateTime? openTime;

    if (candles.isNotEmpty) {
      openPrice = candles.first.openPrice;
      openTime = candles.first.beginsAt;
      prevClose = candles.last.closePrice;
      prevCloseTime = candles.last.beginsAt;
    }

    final cleanSymbol = yahooSymbol.endsWith('=X')
        ? yahooSymbol.substring(0, yahooSymbol.length - 2)
        : yahooSymbol;

    return ForexHistoricals(
      bounds,
      interval,
      span,
      cleanSymbol,
      symbolOrPairId,
      prevClose,
      prevCloseTime,
      openPrice,
      openTime,
      candles,
    );
  }
}

class MarketIndicesModel extends ValueNotifier<dynamic> {
  MarketIndicesModel(super.initialValue);

  void set(dynamic newValue) {
    value = newValue;
  }
}
