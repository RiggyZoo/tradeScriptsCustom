#!/usr/bin/env python3
"""
News Analyzer using OpenAI GPT for MT5 Trading Bot
Analyzes forex news and provides trading signals
"""

import openai
import json
import requests
from datetime import datetime
import os

# ==========================================
# CONFIGURATION
# ==========================================
# ВАЖНО: Установите переменную окружения OPENAI_API_KEY
# Windows: setx OPENAI_API_KEY "your-key-here"
# Linux/Mac: export OPENAI_API_KEY="your-key-here"
OPENAI_API_KEY = os.getenv('OPENAI_API_KEY', '')
GPT_MODEL = "gpt-4"  # или "gpt-3.5-turbo" (дешевле)

# News sources
NEWS_SOURCES = {
    'forexfactory': 'https://www.forexfactory.com/calendar',
    'investing': 'https://www.investing.com/economic-calendar/',
    'tradingeconomics': 'https://tradingeconomics.com/calendar'
}

# ==========================================
# GPT ANALYSIS
# ==========================================

def analyze_news_with_gpt(news_title, news_details, affected_currency):
    """
    Send news to GPT for analysis
    Returns trading signal and explanation
    """

    if not OPENAI_API_KEY:
        print("⚠️ OPENAI_API_KEY not set! Please set environment variable.")
        return None

    print(f"\nAnalyzing: {news_title}")
    print(f"Currency: {affected_currency}")

    # Prepare prompt for GPT
    prompt = f"""
You are a professional forex trader analyzing economic news.

NEWS TITLE: {news_title}
DETAILS: {news_details}
AFFECTED CURRENCY: {affected_currency}

Analyze this news and provide:
1. IMPACT: High/Medium/Low
2. DIRECTION: Bullish/Bearish/Neutral for the currency
3. TRADING SIGNAL: BUY/SELL/HOLD and which pairs
4. CONFIDENCE: 0-100%
5. EXPLANATION: Brief reasoning (2-3 sentences)

Format your response as JSON:
{{
    "impact": "High/Medium/Low",
    "direction": "Bullish/Bearish/Neutral",
    "signal": "BUY/SELL/HOLD",
    "pairs": ["EURUSD", "GBPUSD"],
    "confidence": 85,
    "explanation": "Your explanation here"
}}
"""

    try:
        # Call OpenAI API
        openai.api_key = OPENAI_API_KEY

        response = openai.ChatCompletion.create(
            model=GPT_MODEL,
            messages=[
                {"role": "system", "content": "You are a professional forex analyst. Always respond with valid JSON."},
                {"role": "user", "content": prompt}
            ],
            temperature=0.3,  # Lower = more conservative
            max_tokens=500
        )

        # Parse response
        gpt_response = response.choices[0].message.content

        # Extract JSON from response
        import re
        json_match = re.search(r'\{.*\}', gpt_response, re.DOTALL)
        if json_match:
            analysis = json.loads(json_match.group())
            return analysis
        else:
            print("✗ Could not parse GPT response as JSON")
            return None

    except Exception as e:
        print(f"✗ Error calling GPT API: {e}")
        return None

# ==========================================
# EXAMPLE NEWS SCENARIOS
# ==========================================

EXAMPLE_NEWS = [
    {
        "title": "Fed Raises Interest Rates by 0.50%",
        "details": "Federal Reserve increases rates more than expected, citing inflation concerns",
        "currency": "USD",
        "timestamp": "2024-10-24 14:00:00"
    },
    {
        "title": "ECB Keeps Rates Unchanged",
        "details": "European Central Bank holds rates steady at 4.0%, disappointing hawks",
        "currency": "EUR",
        "timestamp": "2024-10-24 12:45:00"
    },
    {
        "title": "UK Inflation Drops to 2.1%",
        "details": "UK CPI falls below expectations, raising hopes for rate cuts",
        "currency": "GBP",
        "timestamp": "2024-10-24 09:00:00"
    },
    {
        "title": "US NFP Beats Expectations",
        "details": "Non-Farm Payrolls: 250K vs 180K expected. Strong labor market",
        "currency": "USD",
        "timestamp": "2024-10-24 13:30:00"
    }
]

# ==========================================
# BATCH ANALYSIS
# ==========================================

def analyze_multiple_news(news_list):
    """Analyze multiple news items"""

    results = []

    for news in news_list:
        print("\n" + "="*60)

        analysis = analyze_news_with_gpt(
            news['title'],
            news['details'],
            news['currency']
        )

        if analysis:
            analysis['news_title'] = news['title']
            analysis['currency'] = news['currency']
            analysis['timestamp'] = news['timestamp']
            results.append(analysis)

            # Print summary
            print(f"\n✓ Analysis complete:")
            print(f"  Impact: {analysis.get('impact', 'N/A')}")
            print(f"  Direction: {analysis.get('direction', 'N/A')}")
            print(f"  Signal: {analysis.get('signal', 'N/A')}")
            print(f"  Pairs: {', '.join(analysis.get('pairs', []))}")
            print(f"  Confidence: {analysis.get('confidence', 0)}%")
            print(f"  Explanation: {analysis.get('explanation', 'N/A')}")
        else:
            print("✗ Analysis failed")

    return results

# ==========================================
# SAVE FOR MT5
# ==========================================

def save_for_mt5(analyses):
    """Save analysis results for MT5 bot to read"""

    output_file = 'gpt_news_analysis.json'

    with open(output_file, 'w', encoding='utf-8') as f:
        json.dump(analyses, f, indent=2, ensure_ascii=False)

    print(f"\n✓ Saved {len(analyses)} analyses to {output_file}")

    # Also create simple signals file
    signals = {}
    for analysis in analyses:
        currency = analysis.get('currency')
        if currency:
            signals[currency] = {
                'signal': analysis.get('signal', 'HOLD'),
                'confidence': analysis.get('confidence', 0),
                'direction': analysis.get('direction', 'Neutral')
            }

    with open('gpt_signals.json', 'w') as f:
        json.dump(signals, f, indent=2)

    print(f"✓ Saved signals to gpt_signals.json")

# ==========================================
# MAIN
# ==========================================

def main():
    """Main execution"""

    print("="*60)
    print("GPT News Analyzer for MT5 Trading Bot")
    print("="*60)

    # Check API key
    if not OPENAI_API_KEY:
        print("\n⚠️  WARNING: OPENAI_API_KEY environment variable not set!")
        print("\nTo set it:")
        print("  Windows: setx OPENAI_API_KEY \"your-key-here\"")
        print("  Linux/Mac: export OPENAI_API_KEY=\"your-key-here\"")
        print("\nFor testing, using example news...\n")

    # Use example news
    print("\n📰 Analyzing example news scenarios...\n")
    analyses = analyze_multiple_news(EXAMPLE_NEWS)

    # Save results
    if analyses:
        save_for_mt5(analyses)

        print("\n" + "="*60)
        print("✓ Analysis complete!")
        print("="*60)
        print("\nTo use in MT5:")
        print("1. Copy gpt_news_analysis.json to MT5 Files folder")
        print("2. Bot will read signals from gpt_signals.json")
        print("\nRun this before major news events")
        print("\n⚠️  Note: Each GPT API call costs ~$0.01-0.03")
    else:
        print("\n✗ No analyses generated")

if __name__ == "__main__":
    main()
