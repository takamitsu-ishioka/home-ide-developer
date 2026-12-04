# Turn a Cost Explorer get-cost-and-usage response (stdin, JSON) into rows of
# month, service, amount, unit. Called only from aws_cost_monthly_get.sh.
import json
import sys


def main():
    fmt = sys.argv[1]
    data = json.load(sys.stdin)
    rows = []
    for period in data.get("ResultsByTime", []):
        month = period["TimePeriod"]["Start"][:7]
        for group in period.get("Groups", []):
            cost = group["Metrics"]["UnblendedCost"]
            amount = float(cost["Amount"])
            if amount == 0:
                continue
            rows.append({"month": month, "service": group["Keys"][0],
                         "amount": round(amount, 2), "unit": cost["Unit"]})
    rows.sort(key=lambda r: (r["month"], -r["amount"]))
    if fmt == "json":
        json.dump(rows, sys.stdout, ensure_ascii=False, indent=2)
        print()
        return
    for r in rows:
        print(f'{r["month"]}\t{r["service"]}\t{r["amount"]:.2f}\t{r["unit"]}')
    totals = {}
    for r in rows:
        totals[r["month"]] = totals.get(r["month"], 0) + r["amount"]
    for month, total in sorted(totals.items()):
        print(f"{month}\tTOTAL\t{total:.2f}\t{rows[0]['unit']}")


main()
