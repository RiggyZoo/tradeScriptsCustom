#!/usr/bin/env python3
"""
COT Data Downloader for MT5 Trading Bot
Downloads and parses Commitment of Traders reports from CFTC
"""

import requests
import pandas as pd
from datetime import datetime
import json
import os

# URLs for COT data
COT_FUTURES_URL = "https://www.cftc.gov/files/dea/history/fut_fin_txt_2024.zip"

# Currency codes in COT reports
CURRENCY_CODES = {
    'EUR': 'EURO FX',
    'GBP': 'BRITISH POUND STERLING',
    'JPY': 'JAPANESE YEN',
    'AUD': 'AUSTRALIAN DOLLAR',
    'CAD': 'CANADIAN DOLLAR',
    'CHF': 'SWISS FRANC',
    'NZD': 'NEW ZEALAND DOLLAR'
}

def download_cot_data():
    """Download latest COT report from CFTC"""
    print("Downloading COT data from CFTC...")

    try:
        response = requests.get(COT_FUTURES_URL, timeout=30)
        response.raise_for_status()

        # Save zip file
        with open('cot_data.zip', 'wb') as f:
            f.write(response.content)

        print("✓ Downloaded successfully")
        return True

    except Exception as e:
        print(f"✗ Error downloading: {e}")
        return False

def parse_cot_data():
    """Parse COT data for forex currencies"""
    print("Parsing COT data...")

    try:
        # Read the TXT file from zip
        import zipfile
        with zipfile.ZipFile('cot_data.zip', 'r') as z:
            # Find the text file
            txt_files = [f for f in z.namelist() if f.endswith('.txt')]
            if not txt_files:
                print("✗ No TXT file found in zip")
                return None

            # Read latest file
            with z.open(txt_files[0]) as f:
                # Parse fixed-width format
                df = pd.read_csv(f, delimiter=',')

        print(f"✓ Parsed {len(df)} rows")
        return df

    except Exception as e:
        print(f"✗ Error parsing: {e}")
        return None

def extract_currency_data(df):
    """Extract relevant data for each currency"""

    cot_analysis = {}

    for currency, cot_name in CURRENCY_CODES.items():
        try:
            # Filter for this currency
            currency_df = df[df['Market_and_Exchange_Names'].str.contains(cot_name, case=False, na=False)]

            if currency_df.empty:
                continue

            # Get latest week
            latest = currency_df.iloc[-1]

            # Extract positions (in contracts)
            cot_analysis[currency] = {
                'report_date': latest.get('Report_Date_as_MM_DD_YYYY', 'N/A'),
                'commercial_long': int(latest.get('Comm_Positions_Long_All', 0)),
                'commercial_short': int(latest.get('Comm_Positions_Short_All', 0)),
                'large_spec_long': int(latest.get('NonComm_Positions_Long_All', 0)),
                'large_spec_short': int(latest.get('NonComm_Positions_Short_All', 0)),
                'small_spec_long': int(latest.get('NonRept_Positions_Long_All', 0)),
                'small_spec_short': int(latest.get('NonRept_Positions_Short_All', 0)),
                'open_interest': int(latest.get('Open_Interest_All', 0))
            }

            # Calculate net positions
            cot_analysis[currency]['commercial_net'] = (
                cot_analysis[currency]['commercial_long'] -
                cot_analysis[currency]['commercial_short']
            )
            cot_analysis[currency]['large_spec_net'] = (
                cot_analysis[currency]['large_spec_long'] -
                cot_analysis[currency]['large_spec_short']
            )
            cot_analysis[currency]['small_spec_net'] = (
                cot_analysis[currency]['small_spec_long'] -
                cot_analysis[currency]['small_spec_short']
            )

            # Sentiment analysis
            if cot_analysis[currency]['large_spec_net'] > 0:
                cot_analysis[currency]['sentiment'] = 'BULLISH'
            elif cot_analysis[currency]['large_spec_net'] < 0:
                cot_analysis[currency]['sentiment'] = 'BEARISH'
            else:
                cot_analysis[currency]['sentiment'] = 'NEUTRAL'

            print(f"✓ {currency}: {cot_analysis[currency]['sentiment']} (Net: {cot_analysis[currency]['large_spec_net']:,})")

        except Exception as e:
            print(f"✗ Error processing {currency}: {e}")
            continue

    return cot_analysis

def save_for_mt5(cot_data):
    """Save in format readable by MT5"""

    # Save as JSON
    output_file = 'cot_analysis.json'
    with open(output_file, 'w') as f:
        json.dump(cot_data, f, indent=2)

    print(f"\n✓ Saved to {output_file}")

    # Also save as CSV for easy reading
    csv_data = []
    for currency, data in cot_data.items():
        csv_data.append({
            'Currency': currency,
            'Sentiment': data['sentiment'],
            'Large_Spec_Net': data['large_spec_net'],
            'Commercial_Net': data['commercial_net'],
            'Report_Date': data['report_date']
        })

    df_output = pd.DataFrame(csv_data)
    df_output.to_csv('cot_analysis.csv', index=False)
    print(f"✓ Saved to cot_analysis.csv")

    return output_file

def main():
    """Main execution"""
    print("=" * 50)
    print("COT Data Downloader for MT5 Trading Bot")
    print("=" * 50)
    print()

    # Step 1: Download
    if not download_cot_data():
        return

    # Step 2: Parse
    df = parse_cot_data()
    if df is None:
        return

    # Step 3: Extract currency data
    cot_data = extract_currency_data(df)
    if not cot_data:
        print("✗ No currency data extracted")
        return

    # Step 4: Save for MT5
    save_for_mt5(cot_data)

    print("\n" + "=" * 50)
    print("✓ COT analysis complete!")
    print("=" * 50)
    print("\nTo use in MT5:")
    print("1. Copy cot_analysis.json to MT5 Files folder")
    print("2. Bot will read this file automatically")
    print("\nRun this script weekly (after Friday COT release)")

if __name__ == "__main__":
    main()
