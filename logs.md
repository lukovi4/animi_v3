{
  "canvas" : {
    "fps" : 30,
    "frameCount" : 300,
    "height" : 1920,
    "width" : 1080
  },
  "nodes" : [
    {
      "id" : "root",
      "in" : 0,
      "out" : 300,
      "ty" : "group"
    },
    {
      "ext" : {
        "animId" : "anim-1",
        "slotH" : "960",
        "slotW" : "540",
        "slotX" : "0",
        "slotY" : "0"
      },
      "id" : "mb_block-1",
      "in" : 0,
      "out" : 300,
      "parent" : "root",
      "tr" : {
        "o" : {
          "t" : "float",
          "v" : 1
        },
        "p" : {
          "t" : "vec2",
          "v" : [
            270,
            480
          ]
        },
        "r" : {
          "t" : "float",
          "v" : 0
        },
        "s" : {
          "t" : "vec2",
          "v" : [
            1,
            1
          ]
        }
      },
      "ty" : "null"
    },
    {
      "ext" : {
        "imgH" : "1000",
        "imgW" : "1000",
        "slotH" : "960",
        "slotW" : "540"
      },
      "id" : "img_block-1",
      "in" : 0,
      "out" : 300,
      "parent" : "mb_block-1",
      "res" : "img_block-1",
      "tr" : {
        "a" : {
          "t" : "vec2",
          "v" : [
            500,
            500
          ]
        },
        "o" : {
          "t" : "float",
          "v" : 1
        },
        "p" : {
          "t" : "vec2",
          "v" : [
            0,
            0
          ]
        },
        "r" : {
          "t" : "float",
          "v" : 0
        },
        "s" : {
          "t" : "vec2",
          "v" : [
            0.96,
            0.96
          ]
        }
      },
      "ty" : "image"
    },
    {
      "id" : "pc_block-1",
      "in" : 0,
      "out" : 300,
      "parent" : "mb_block-1",
      "ref" : "anim_anim-1",
      "time" : {
        "t" : "float",
        "v" : 0
      },
      "tr" : {
        "o" : {
          "t" : "float",
          "v" : 1
        },
        "p" : {
          "t" : "vec2",
          "v" : [
            0,
            0
          ]
        },
        "r" : {
          "t" : "float",
          "v" : 0
        },
        "s" : {
          "t" : "vec2",
          "v" : [
            1,
            1
          ]
        }
      },
      "ty" : "precomp"
    },
    {
      "ext" : {
        "animId" : "anim-2",
        "slotH" : "960",
        "slotW" : "540",
        "slotX" : "540",
        "slotY" : "0"
      },
      "id" : "mb_block-2",
      "in" : 0,
      "out" : 300,
      "parent" : "root",
      "tr" : {
        "o" : {
          "t" : "float",
          "v" : 1
        },
        "p" : {
          "t" : "vec2",
          "v" : [
            810,
            480
          ]
        },
        "r" : {
          "t" : "float",
          "v" : 0
        },
        "s" : {
          "t" : "vec2",
          "v" : [
            1,
            1
          ]
        }
      },
      "ty" : "null"
    },
    {
      "ext" : {
        "imgH" : "1000",
        "imgW" : "1000",
        "slotH" : "960",
        "slotW" : "540"
      },
      "id" : "img_block-2",
      "in" : 0,
      "out" : 300,
      "parent" : "mb_block-2",
      "res" : "img_block-2",
      "tr" : {
        "a" : {
          "t" : "vec2",
          "v" : [
            500,
            500
          ]
        },
        "o" : {
          "t" : "float",
          "v" : 1
        },
        "p" : {
          "t" : "vec2",
          "v" : [
            0,
            0
          ]
        },
        "r" : {
          "t" : "float",
          "v" : 0
        },
        "s" : {
          "t" : "vec2",
          "v" : [
            0.96,
            0.96
          ]
        }
      },
      "ty" : "image"
    },
    {
      "id" : "pc_block-2",
      "in" : 0,
      "out" : 300,
      "parent" : "mb_block-2",
      "ref" : "anim_anim-2",
      "time" : {
        "t" : "float",
        "v" : 0
      },
      "tr" : {
        "o" : {
          "t" : "float",
          "v" : 1
        },
        "p" : {
          "t" : "vec2",
          "v" : [
            0,
            0
          ]
        },
        "r" : {
          "t" : "float",
          "v" : 0
        },
        "s" : {
          "t" : "vec2",
          "v" : [
            1,
            1
          ]
        }
      },
      "ty" : "precomp"
    },
    {
      "ext" : {
        "animId" : "anim-3",
        "slotH" : "960",
        "slotW" : "540",
        "slotX" : "0",
        "slotY" : "960"
      },
      "id" : "mb_block-3",
      "in" : 0,
      "out" : 300,
      "parent" : "root",
      "tr" : {
        "o" : {
          "t" : "float",
          "v" : 1
        },
        "p" : {
          "t" : "vec2",
          "v" : [
            270,
            1440
          ]
        },
        "r" : {
          "t" : "float",
          "v" : 0
        },
        "s" : {
          "t" : "vec2",
          "v" : [
            1,
            1
          ]
        }
      },
      "ty" : "null"
    },
    {
      "ext" : {
        "imgH" : "1000",
        "imgW" : "1000",
        "slotH" : "960",
        "slotW" : "540"
      },
      "id" : "img_block-3",
      "in" : 0,
      "out" : 300,
      "parent" : "mb_block-3",
      "res" : "img_block-3",
      "tr" : {
        "a" : {
          "t" : "vec2",
          "v" : [
            500,
            500
          ]
        },
        "o" : {
          "t" : "float",
          "v" : 1
        },
        "p" : {
          "t" : "vec2",
          "v" : [
            0,
            0
          ]
        },
        "r" : {
          "t" : "float",
          "v" : 0
        },
        "s" : {
          "t" : "vec2",
          "v" : [
            0.96,
            0.96
          ]
        }
      },
      "ty" : "image"
    },
    {
      "id" : "pc_block-3",
      "in" : 0,
      "out" : 300,
      "parent" : "mb_block-3",
      "ref" : "anim_anim-3",
      "time" : {
        "t" : "float",
        "v" : 0
      },
      "tr" : {
        "o" : {
          "t" : "float",
          "v" : 1
        },
        "p" : {
          "t" : "vec2",
          "v" : [
            0,
            0
          ]
        },
        "r" : {
          "t" : "float",
          "v" : 0
        },
        "s" : {
          "t" : "vec2",
          "v" : [
            1,
            1
          ]
        }
      },
      "ty" : "precomp"
    },
    {
      "ext" : {
        "animId" : "anim-4",
        "slotH" : "960",
        "slotW" : "540",
        "slotX" : "540",
        "slotY" : "960"
      },
      "id" : "mb_block-4",
      "in" : 0,
      "out" : 300,
      "parent" : "root",
      "tr" : {
        "o" : {
          "t" : "float",
          "v" : 1
        },
        "p" : {
          "t" : "vec2",
          "v" : [
            810,
            1440
          ]
        },
        "r" : {
          "t" : "float",
          "v" : 0
        },
        "s" : {
          "t" : "vec2",
          "v" : [
            1,
            1
          ]
        }
      },
      "ty" : "null"
    },
    {
      "ext" : {
        "imgH" : "1000",
        "imgW" : "1000",
        "slotH" : "960",
        "slotW" : "540"
      },
      "id" : "img_block-4",
      "in" : 0,
      "out" : 300,
      "parent" : "mb_block-4",
      "res" : "img_block-4",
      "tr" : {
        "a" : {
          "t" : "vec2",
          "v" : [
            500,
            500
          ]
        },
        "o" : {
          "t" : "float",
          "v" : 1
        },
        "p" : {
          "t" : "vec2",
          "v" : [
            0,
            0
          ]
        },
        "r" : {
          "t" : "float",
          "v" : 0
        },
        "s" : {
          "t" : "vec2",
          "v" : [
            0.96,
            0.96
          ]
        }
      },
      "ty" : "image"
    },
    {
      "id" : "pc_block-4",
      "in" : 0,
      "out" : 300,
      "parent" : "mb_block-4",
      "ref" : "anim_anim-4",
      "time" : {
        "t" : "float",
        "v" : 0
      },
      "tr" : {
        "o" : {
          "t" : "float",
          "v" : 1
        },
        "p" : {
          "t" : "vec2",
          "v" : [
            0,
            0
          ]
        },
        "r" : {
          "t" : "float",
          "v" : 0
        },
        "s" : {
          "t" : "vec2",
          "v" : [
            1,
            1
          ]
        }
      },
      "ty" : "precomp"
    }
  ],
  "renderOrder" : [
    "img_block-1",
    "pc_block-1",
    "img_block-2",
    "pc_block-2",
    "img_block-3",
    "pc_block-3",
    "img_block-4",
    "pc_block-4"
  ],
  "requires" : [
    "core.v1"
  ],
  "resources" : {
    "images" : {
      "img_block-1" : {
        "alpha" : "straight",
        "cs" : "srgb",
        "h" : 1000,
        "uri" : "bundle:\/\/placeholder.png",
        "w" : 1000
      },
      "img_block-2" : {
        "alpha" : "straight",
        "cs" : "srgb",
        "h" : 1000,
        "uri" : "bundle:\/\/placeholder.png",
        "w" : 1000
      },
      "img_block-3" : {
        "alpha" : "straight",
        "cs" : "srgb",
        "h" : 1000,
        "uri" : "bundle:\/\/placeholder.png",
        "w" : 1000
      },
      "img_block-4" : {
        "alpha" : "straight",
        "cs" : "srgb",
        "h" : 1000,
        "uri" : "bundle:\/\/placeholder.png",
        "w" : 1000
      },
      "placeholder" : {
        "alpha" : "straight",
        "cs" : "srgb",
        "h" : 1,
        "uri" : "bundle:\/\/images\/placeholder.png",
        "w" : 1
      }
    },
    "precomps" : {
      "anim_anim-1" : {
        "sceneIR" : {
          "canvas" : {
            "fps" : 30,
            "frameCount" : 300,
            "height" : 1920,
            "width" : 1080
          },
          "nodes" : [
            {
              "id" : "l_1",
              "in" : 0,
              "name" : "img_1.1",
              "out" : 300,
              "ref" : "comp_0",
              "start" : 0,
              "time" : {
                "t" : "float",
                "v" : 0
              },
              "tr" : {
                "a" : {
                  "t" : "vec2",
                  "v" : [
                    270,
                    480
                  ]
                },
                "o" : {
                  "k" : [
                    {
                      "e" : {
                        "in" : [
                          0.667,
                          1
                        ],
                        "out" : [
                          0.333,
                          0
                        ]
                      },
                      "f" : 0,
                      "v" : 0
                    },
                    {
                      "f" : 30,
                      "v" : 1
                    }
                  ],
                  "t" : "float"
                },
                "p" : {
                  "t" : "vec2",
                  "v" : [
                    270,
                    480
                  ]
                },
                "r" : {
                  "t" : "float",
                  "v" : 0
                },
                "s" : {
                  "t" : "vec2",
                  "v" : [
                    1,
                    1
                  ]
                }
              },
              "ty" : "precomp"
            }
          ],
          "renderOrder" : [
            "l_1"
          ],
          "requires" : [
            "core.v1"
          ],
          "resources" : {
            "images" : {
              "image_0" : {
                "alpha" : "straight",
                "cs" : "srgb",
                "h" : 960,
                "uri" : "bundle:\/\/images\/img_1.png",
                "w" : 540
              }
            },
            "precomps" : {
              "comp_0" : {
                "sceneIR" : {
                  "canvas" : {
                    "fps" : 30,
                    "frameCount" : 300,
                    "height" : 1920,
                    "width" : 1080
                  },
                  "nodes" : [
                    {
                      "id" : "l_1",
                      "in" : 0,
                      "masks" : [
                        {
                          "inv" : false,
                          "op" : "add",
                          "path" : {
                            "t" : "path",
                            "v" : {
                              "c" : true,
                              "i" : [
                                [
                                  0,
                                  0
                                ],
                                [
                                  0,
                                  0
                                ],
                                [
                                  0,
                                  0
                                ],
                                [
                                  0,
                                  0
                                ]
                              ],
                              "o" : [
                                [
                                  0,
                                  0
                                ],
                                [
                                  0,
                                  0
                                ],
                                [
                                  0,
                                  0
                                ],
                                [
                                  0,
                                  0
                                ]
                              ],
                              "p" : [
                                [
                                  540,
                                  0
                                ],
                                [
                                  0,
                                  314.915
                                ],
                                [
                                  0,
                                  960
                                ],
                                [
                                  540,
                                  645.085
                                ]
                              ]
                            }
                          }
                        }
                      ],
                      "name" : "img_1.png",
                      "out" : 300,
                      "res" : "image_0",
                      "start" : 0,
                      "tr" : {
                        "a" : {
                          "t" : "vec2",
                          "v" : [
                            270,
                            480
                          ]
                        },
                        "o" : {
                          "t" : "float",
                          "v" : 1
                        },
                        "p" : {
                          "t" : "vec2",
                          "v" : [
                            270,
                            480
                          ]
                        },
                        "r" : {
                          "t" : "float",
                          "v" : 0
                        },
                        "s" : {
                          "t" : "vec2",
                          "v" : [
                            1,
                            1
                          ]
                        }
                      },
                      "ty" : "image"
                    }
                  ],
                  "renderOrder" : [
                    "l_1"
                  ],
                  "requires" : [
                    "core.v1"
                  ],
                  "version" : 1
                }
              }
            }
          },
          "version" : 1
        }
      },
      "anim_anim-2" : {
        "sceneIR" : {
          "canvas" : {
            "fps" : 30,
            "frameCount" : 300,
            "height" : 1920,
            "width" : 1080
          },
          "nodes" : [
            {
              "id" : "l_1",
              "in" : 30,
              "name" : "img_1.2_parent",
              "out" : 300,
              "start" : 30,
              "tr" : {
                "a" : {
                  "t" : "vec2",
                  "v" : [
                    50,
                    50
                  ]
                },
                "o" : {
                  "t" : "float",
                  "v" : 0
                },
                "p" : {
                  "k" : [
                    {
                      "e" : {
                        "in" : [
                          0.667,
                          1
                        ],
                        "out" : [
                          0.333,
                          0
                        ]
                      },
                      "f" : 30,
                      "v" : [
                        810,
                        -480
                      ]
                    },
                    {
                      "f" : 60,
                      "v" : [
                        810,
                        480
                      ]
                    }
                  ],
                  "t" : "vec2"
                },
                "r" : {
                  "t" : "float",
                  "v" : 0
                },
                "s" : {
                  "t" : "vec2",
                  "v" : [
                    1,
                    1
                  ]
                }
              },
              "ty" : "null"
            },
            {
              "fill" : {
                "color" : {
                  "t" : "color",
                  "v" : [
                    0,
                    0,
                    0,
                    1
                  ]
                },
                "opacity" : {
                  "t" : "float",
                  "v" : 1
                }
              },
              "id" : "l_2",
              "in" : 30,
              "name" : "img_1.2_mask",
              "out" : 300,
              "parent" : "l_1",
              "path" : {
                "t" : "path",
                "v" : {
                  "c" : true,
                  "i" : [
                    [
                      0,
                      0
                    ],
                    [
                      0,
                      0
                    ],
                    [
                      0,
                      0
                    ],
                    [
                      0,
                      0
                    ]
                  ],
                  "o" : [
                    [
                      0,
                      0
                    ],
                    [
                      0,
                      0
                    ],
                    [
                      0,
                      0
                    ],
                    [
                      0,
                      0
                    ]
                  ],
                  "p" : [
                    [
                      270,
                      -160
                    ],
                    [
                      270,
                      480
                    ],
                    [
                      -270,
                      160
                    ],
                    [
                      -270,
                      -480
                    ]
                  ]
                }
              },
              "start" : 30,
              "tr" : {
                "a" : {
                  "t" : "vec2",
                  "v" : [
                    -25.149,
                    69.596
                  ]
                },
                "o" : {
                  "t" : "float",
                  "v" : 1
                },
                "p" : {
                  "t" : "vec2",
                  "v" : [
                    50,
                    50
                  ]
                },
                "r" : {
                  "t" : "float",
                  "v" : 0
                },
                "s" : {
                  "t" : "vec2",
                  "v" : [
                    1,
                    1
                  ]
                }
              },
              "ty" : "shape"
            },
            {
              "id" : "l_3",
              "in" : 30,
              "matte" : {
                "mode" : "alpha",
                "ref" : "l_2"
              },
              "name" : "img_1.2",
              "out" : 300,
              "parent" : "l_1",
              "ref" : "comp_0",
              "start" : 30,
              "time" : {
                "t" : "float",
                "v" : 0
              },
              "tr" : {
                "a" : {
                  "t" : "vec2",
                  "v" : [
                    270,
                    480
                  ]
                },
                "o" : {
                  "t" : "float",
                  "v" : 1
                },
                "p" : {
                  "t" : "vec2",
                  "v" : [
                    50,
                    50
                  ]
                },
                "r" : {
                  "t" : "float",
                  "v" : 0
                },
                "s" : {
                  "t" : "vec2",
                  "v" : [
                    1,
                    1
                  ]
                }
              },
              "ty" : "precomp"
            }
          ],
          "renderOrder" : [
            "l_2",
            "l_3"
          ],
          "requires" : [
            "core.v1"
          ],
          "resources" : {
            "images" : {
              "image_0" : {
                "alpha" : "straight",
                "cs" : "srgb",
                "h" : 960,
                "uri" : "bundle:\/\/images\/img_2.png",
                "w" : 540
              }
            },
            "precomps" : {
              "comp_0" : {
                "sceneIR" : {
                  "canvas" : {
                    "fps" : 30,
                    "frameCount" : 300,
                    "height" : 1920,
                    "width" : 1080
                  },
                  "nodes" : [
                    {
                      "id" : "l_1",
                      "in" : 0,
                      "name" : "img_2.png",
                      "out" : 300,
                      "res" : "image_0",
                      "start" : 0,
                      "tr" : {
                        "a" : {
                          "t" : "vec2",
                          "v" : [
                            270,
                            480
                          ]
                        },
                        "o" : {
                          "t" : "float",
                          "v" : 1
                        },
                        "p" : {
                          "t" : "vec2",
                          "v" : [
                            270,
                            480
                          ]
                        },
                        "r" : {
                          "t" : "float",
                          "v" : 0
                        },
                        "s" : {
                          "t" : "vec2",
                          "v" : [
                            1,
                            1
                          ]
                        }
                      },
                      "ty" : "image"
                    }
                  ],
                  "renderOrder" : [
                    "l_1"
                  ],
                  "requires" : [
                    "core.v1"
                  ],
                  "version" : 1
                }
              }
            }
          },
          "version" : 1
        }
      },
      "anim_anim-3" : {
        "sceneIR" : {
          "canvas" : {
            "fps" : 30,
            "frameCount" : 300,
            "height" : 1920,
            "width" : 1080
          },
          "nodes" : [
            {
              "fill" : {
                "color" : {
                  "t" : "color",
                  "v" : [
                    0,
                    0,
                    0,
                    1
                  ]
                },
                "opacity" : {
                  "t" : "float",
                  "v" : 1
                }
              },
              "id" : "l_1",
              "in" : 60,
              "name" : "img_1.3_mask",
              "out" : 300,
              "path" : {
                "t" : "path",
                "v" : {
                  "c" : true,
                  "i" : [
                    [
                      0,
                      0
                    ],
                    [
                      0,
                      0
                    ],
                    [
                      0,
                      0
                    ],
                    [
                      0,
                      0
                    ]
                  ],
                  "o" : [
                    [
                      0,
                      0
                    ],
                    [
                      0,
                      0
                    ],
                    [
                      0,
                      0
                    ],
                    [
                      0,
                      0
                    ]
                  ],
                  "p" : [
                    [
                      270,
                      -160
                    ],
                    [
                      270,
                      480
                    ],
                    [
                      -270,
                      160
                    ],
                    [
                      -270,
                      -480
                    ]
                  ]
                }
              },
              "start" : 60,
              "tr" : {
                "a" : {
                  "t" : "vec2",
                  "v" : [
                    -25.149,
                    69.596
                  ]
                },
                "o" : {
                  "k" : [
                    {
                      "e" : {
                        "in" : [
                          0.667,
                          1
                        ],
                        "out" : [
                          0.333,
                          0
                        ]
                      },
                      "f" : 60,
                      "v" : 0
                    },
                    {
                      "f" : 90,
                      "v" : 1
                    }
                  ],
                  "t" : "float"
                },
                "p" : {
                  "t" : "vec2",
                  "v" : [
                    270,
                    1440
                  ]
                },
                "r" : {
                  "t" : "float",
                  "v" : 0
                },
                "s" : {
                  "t" : "vec2",
                  "v" : [
                    1,
                    1
                  ]
                }
              },
              "ty" : "shape"
            },
            {
              "id" : "l_2",
              "in" : 60,
              "matte" : {
                "mode" : "inverted",
                "ref" : "l_1"
              },
              "name" : "img_1.3",
              "out" : 300,
              "ref" : "comp_0",
              "start" : 60,
              "time" : {
                "t" : "float",
                "v" : 0
              },
              "tr" : {
                "a" : {
                  "t" : "vec2",
                  "v" : [
                    0,
                    960
                  ]
                },
                "o" : {
                  "t" : "float",
                  "v" : 1
                },
                "p" : {
                  "t" : "vec2",
                  "v" : [
                    0,
                    1920
                  ]
                },
                "r" : {
                  "t" : "float",
                  "v" : 0
                },
                "s" : {
                  "k" : [
                    {
                      "e" : {
                        "in" : [
                          0.667,
                          1
                        ],
                        "out" : [
                          0.333,
                          0
                        ]
                      },
                      "f" : 60,
                      "v" : [
                        0,
                        0
                      ]
                    },
                    {
                      "f" : 90,
                      "v" : [
                        1,
                        1
                      ]
                    }
                  ],
                  "t" : "vec2"
                }
              },
              "ty" : "precomp"
            }
          ],
          "renderOrder" : [
            "l_1",
            "l_2"
          ],
          "requires" : [
            "core.v1"
          ],
          "resources" : {
            "images" : {
              "image_0" : {
                "alpha" : "straight",
                "cs" : "srgb",
                "h" : 960,
                "uri" : "bundle:\/\/images\/img_3.png",
                "w" : 540
              }
            },
            "precomps" : {
              "comp_0" : {
                "sceneIR" : {
                  "canvas" : {
                    "fps" : 30,
                    "frameCount" : 300,
                    "height" : 1920,
                    "width" : 1080
                  },
                  "nodes" : [
                    {
                      "id" : "l_1",
                      "in" : 0,
                      "name" : "img_3.png",
                      "out" : 300,
                      "res" : "image_0",
                      "start" : 0,
                      "tr" : {
                        "a" : {
                          "t" : "vec2",
                          "v" : [
                            270,
                            480
                          ]
                        },
                        "o" : {
                          "t" : "float",
                          "v" : 1
                        },
                        "p" : {
                          "t" : "vec2",
                          "v" : [
                            270,
                            480
                          ]
                        },
                        "r" : {
                          "t" : "float",
                          "v" : 0
                        },
                        "s" : {
                          "t" : "vec2",
                          "v" : [
                            1,
                            1
                          ]
                        }
                      },
                      "ty" : "image"
                    }
                  ],
                  "renderOrder" : [
                    "l_1"
                  ],
                  "requires" : [
                    "core.v1"
                  ],
                  "version" : 1
                }
              }
            }
          },
          "version" : 1
        }
      },
      "anim_anim-4" : {
        "sceneIR" : {
          "canvas" : {
            "fps" : 30,
            "frameCount" : 300,
            "height" : 1920,
            "width" : 1080
          },
          "nodes" : [
            {
              "id" : "l_1",
              "in" : 90,
              "masks" : [
                {
                  "inv" : false,
                  "op" : "add",
                  "path" : {
                    "t" : "path",
                    "v" : {
                      "c" : true,
                      "i" : [
                        [
                          0,
                          0
                        ],
                        [
                          0,
                          0
                        ],
                        [
                          0,
                          0
                        ],
                        [
                          0,
                          0
                        ]
                      ],
                      "o" : [
                        [
                          0,
                          0
                        ],
                        [
                          0,
                          0
                        ],
                        [
                          0,
                          0
                        ],
                        [
                          0,
                          0
                        ]
                      ],
                      "p" : [
                        [
                          540,
                          0
                        ],
                        [
                          0,
                          314.915
                        ],
                        [
                          0,
                          960
                        ],
                        [
                          540,
                          645.085
                        ]
                      ]
                    }
                  }
                }
              ],
              "name" : "img_1.4",
              "out" : 300,
              "ref" : "comp_0",
              "start" : 90,
              "time" : {
                "t" : "float",
                "v" : 0
              },
              "tr" : {
                "a" : {
                  "t" : "vec2",
                  "v" : [
                    270,
                    480
                  ]
                },
                "o" : {
                  "t" : "float",
                  "v" : 1
                },
                "p" : {
                  "t" : "vec2",
                  "v" : [
                    810,
                    1440
                  ]
                },
                "r" : {
                  "k" : [
                    {
                      "e" : {
                        "in" : [
                          0.667,
                          1
                        ],
                        "out" : [
                          0.333,
                          0
                        ]
                      },
                      "f" : 90,
                      "v" : 0
                    },
                    {
                      "f" : 120,
                      "v" : 6.283185
                    }
                  ],
                  "t" : "float"
                },
                "s" : {
                  "k" : [
                    {
                      "e" : {
                        "in" : [
                          0.833,
                          0.833
                        ],
                        "out" : [
                          0.167,
                          0.167
                        ]
                      },
                      "f" : 90,
                      "v" : [
                        0,
                        0
                      ]
                    },
                    {
                      "f" : 120,
                      "v" : [
                        1,
                        1
                      ]
                    }
                  ],
                  "t" : "vec2"
                }
              },
              "ty" : "precomp"
            }
          ],
          "renderOrder" : [
            "l_1"
          ],
          "requires" : [
            "core.v1"
          ],
          "resources" : {
            "images" : {
              "image_0" : {
                "alpha" : "straight",
                "cs" : "srgb",
                "h" : 960,
                "uri" : "bundle:\/\/images\/img_4.png",
                "w" : 540
              }
            },
            "precomps" : {
              "comp_0" : {
                "sceneIR" : {
                  "canvas" : {
                    "fps" : 30,
                    "frameCount" : 300,
                    "height" : 1920,
                    "width" : 1080
                  },
                  "nodes" : [
                    {
                      "id" : "l_1",
                      "in" : 0,
                      "name" : "img_4.png",
                      "out" : 300,
                      "res" : "image_0",
                      "start" : 0,
                      "tr" : {
                        "a" : {
                          "t" : "vec2",
                          "v" : [
                            270,
                            480
                          ]
                        },
                        "o" : {
                          "t" : "float",
                          "v" : 1
                        },
                        "p" : {
                          "t" : "vec2",
                          "v" : [
                            270,
                            480
                          ]
                        },
                        "r" : {
                          "t" : "float",
                          "v" : 0
                        },
                        "s" : {
                          "t" : "vec2",
                          "v" : [
                            1,
                            1
                          ]
                        }
                      },
                      "ty" : "image"
                    }
                  ],
                  "renderOrder" : [
                    "l_1"
                  ],
                  "requires" : [
                    "core.v1"
                  ],
                  "version" : 1
                }
              }
            }
          },
          "version" : 1
        }
      }
    }
  },
  "version" : 1
}