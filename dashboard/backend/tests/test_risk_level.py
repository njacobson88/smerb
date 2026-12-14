"""determine_risk_level must agree with the REDCap C-SSRS calc field bands."""
import pytest
from risk_assessment import determine_risk_level


@pytest.mark.parametrize("severity,expected", [
    (0, "LOW"), (1, "LOW"), (2, "LOW"),        # REDCap 1 "Low" (items 1-2)
    (3, "MODERATE"),                           # REDCap 2 "Moderate" (item 3)
    (4, "HIGH"), (5, "HIGH"), (6, "HIGH"),     # REDCap 3 "High" (items 4/5, behavior)
])
def test_cssrs_bands_match_redcap(severity, expected):
    assert determine_risk_level(0, severity, False) == expected


def test_ema_bands_unchanged():
    assert determine_risk_level(29, 0, False) == "LOW"
    assert determine_risk_level(30, 0, False) == "MODERATE"
    assert determine_risk_level(70, 0, False) == "HIGH"


def test_imminent_wins():
    assert determine_risk_level(0, 0, True) == "IMMINENT"
