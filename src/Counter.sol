// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/// @dev Minimal scaffold contract so compile/test paths are exercised out of the box.
contract Counter {
    uint256 public number;

    function setNumber(uint256 newNumber) public {
        number = newNumber;
    }

    function increment() public {
        number += 1;
    }
}
