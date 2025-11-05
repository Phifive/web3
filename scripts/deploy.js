const hre = require("hardhat");

async function main() {
  console.log("Deploying ...");

  const CreatorArtwork = await hre.ethers.getContractFactory("CreatorArtwork");


  const contract = await CreatorArtwork.deploy();

  await contract.waitForDeployment();

  const contractAddress = await contract.getAddress();
  console.log("CreatorArtwork contract deployed to:", contractAddress, "🚀");

  const fs = require("fs");
  const contractInfo = {
    address: contractAddress,
    deployedAt: new Date().toISOString(),
  };

  fs.writeFileSync(
    "./info-address.json",
    JSON.stringify(contractInfo, null, 2)
  );
  console.log("Contract address saved to info-address.json");
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
