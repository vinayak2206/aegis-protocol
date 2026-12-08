Optional extra tests (NOT run or compiled by the author; written without a compiler).
1. cp optional/Coverage.t.sol contracts/test/unit/Coverage.t.sol
2. cd contracts && forge test --match-contract CoverageTest
3. If it does not compile or any test fails, delete contracts/test/unit/Coverage.t.sol: the project is complete without it.
4. If all pass, run ./scripts/run-everything.sh. verify-paper.py will then report coverage MISMATCHes, which is expected: send me
   docs/security/coverage.txt (or update the coverage table in the paper) and also change the test counts (50 / 49 / 53) in README and paper.
