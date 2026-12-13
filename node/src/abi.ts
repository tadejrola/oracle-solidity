/** The parts of the OracleCoordinator ABI the reporter uses. */
export const coordinatorAbi = [
  {
    type: "event",
    name: "Requested",
    inputs: [
      { name: "requestId", type: "bytes32", indexed: true },
      { name: "consumer", type: "address", indexed: true },
      { name: "url", type: "string", indexed: false },
      { name: "path", type: "string", indexed: false },
      { name: "callbackGasLimit", type: "uint32", indexed: false },
    ],
  },
  {
    type: "function",
    name: "fulfill",
    stateMutability: "nonpayable",
    inputs: [
      { name: "requestId", type: "bytes32" },
      { name: "success", type: "bool" },
      { name: "result", type: "string" },
    ],
    outputs: [],
  },
  {
    type: "function",
    name: "isPending",
    stateMutability: "view",
    inputs: [{ name: "requestId", type: "bytes32" }],
    outputs: [{ name: "", type: "bool" }],
  },
  {
    type: "function",
    name: "isReporter",
    stateMutability: "view",
    inputs: [{ name: "account", type: "address" }],
    outputs: [{ name: "", type: "bool" }],
  },
] as const;
