import { assessTrade, validateYieldProposal } from "../src/riskguard-agent";

describe("RiskGuard yield harvesting validation", () => {
  it("blocks naked covered calls when uncovered shares are too low", () => {
    const res = validateYieldProposal(
      {
        symbol: "AAPL",
        yieldStrategy: "covered_call",
        contracts: 2,
        strike: 230,
      },
      {
        buyingPower: 50000,
        AAPL: { quantity: 150, price: 225 },
        committedShortCallShares: { AAPL: 100 },
      }
    );
    expect(res).not.toBeNull();
    expect(res?.approved).toBe(false);
    expect(res?.reason).toContain("Naked call blocked");
  });

  it("approves covered calls when uncovered shares cover size", async () => {
    const res = await assessTrade(
      {
        symbol: "AAPL",
        yieldStrategy: "covered_call",
        contracts: 2,
        strike: 230,
      },
      {
        buyingPower: 1000,
        AAPL: { quantity: 200, price: 225 },
      },
      {}
    );
    expect(res.approved).toBe(true);
    expect(res.reason).toContain("Covered call validated");
  });

  it("blocks cash-secured puts without 100% cash collateral", async () => {
    const res = await assessTrade(
      {
        symbol: "MSFT",
        yieldStrategy: "cash_secured_put",
        contracts: 1,
        strike: 400,
      },
      {
        buyingPower: 35000,
      },
      {}
    );
    expect(res.approved).toBe(false);
    expect(res.reason).toContain("Insufficient CSP collateral");
  });

  it("approves cash-secured puts with 100% cash collateral", () => {
    const res = validateYieldProposal(
      {
        symbol: "MSFT",
        yieldStrategy: "cash_secured_put",
        contracts: 1,
        strike: 400,
      },
      {
        buyingPower: 40000,
      }
    );
    expect(res).not.toBeNull();
    expect(res?.approved).toBe(true);
    expect(res?.metrics.requiredCashCollateral).toBe(40000);
  });
});
