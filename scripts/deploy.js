const hre = require("hardhat");
const fs = require("fs");

async function main() {
  const [deployer] = await hre.ethers.getSigners();

  console.log("🚀 Deploying contract with account:", deployer.address);
  const balance = await deployer.provider.getBalance(deployer.address);
  console.log("💰 Account balance:", hre.ethers.formatEther(balance), "PZO");

  const MarketplaceNFT = await hre.ethers.getContractFactory("MarketplaceNFT");

  const feeRecipient = deployer.address;      // trả phí cho deployer
  const platformFeeBps = 250;                 // 2.5%
  const fallbackCreatorCutBps = 500;          // 5%

  const contract = await MarketplaceNFT.deploy(feeRecipient, platformFeeBps, fallbackCreatorCutBps);
  await contract.waitForDeployment();

  console.log("✅ MarketplaceNFT deployed to:", await contract.getAddress());

  const contractInfo = {
    address: await contract.getAddress(),
    deployer: deployer.address,
    network: hre.network.name,
    deployedAt: new Date().toISOString(),
  };

  fs.writeFileSync("./info-address.json", JSON.stringify(contractInfo, null, 2));
  console.log("💾 Contract address saved to info-address.json");
}

main().catch((error) => {
  console.error("❌ Deploy failed:", error);
  process.exitCode = 1;
});
