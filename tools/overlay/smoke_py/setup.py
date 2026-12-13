from setuptools import setup
setup(name='smoke_py', version='0.0.1', packages=['smoke_py'],
      data_files=[('share/ament_index/resource_index/packages', ['resource/smoke_py']),
                  ('share/smoke_py', ['package.xml'])],
      entry_points={'console_scripts': ['probe_sub = smoke_py.probe_sub:main']})
