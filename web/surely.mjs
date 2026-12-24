export const surely = async (work, tries = 5, pause = 200) => {
  try {
    return await work();
  } catch (reason) {
    if (tries === 1) throw reason;
    await new Promise(done => setTimeout(done, pause));
    return surely(work, tries - 1, pause * 2);
  }
};

export const picture = (image, address) => surely(() => {
  image.src = address;
  return image.decode();
}, 3);
