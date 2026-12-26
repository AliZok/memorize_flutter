import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/app_provider.dart';
import '../providers/auth_provider.dart';
import '../services/language_service.dart';
import '../theme/app_colors.dart';
import '../widgets/loading_progress_bar.dart';
import '../widgets/mobile_bottom_nav.dart';
import '../widgets/submit_button.dart';
import 'login_screen.dart';
import 'player_screen.dart';
import 'profile_screen.dart';
import 'quiz_screen.dart';

const _logoBase64 =
    '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAYEBAUEBAYFBQUGBgYHCQ4JCQgICRINDQoOFRIWFhUSFBQXGiEcFxgfGRQUHScdHyIjJSUlFhwpLCgkKyEkJST/2wBDAQYGBgkICREJCREkGBQYJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCT/wAARCAFAAUADASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwD6pooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAMUUUUAFFFFABRRRQAUUUGgAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKDRQaACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAoNFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUGig0AFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRXnXxM+Nei/DyRdOSJ9U1qQApZQtjZnoXbnGewAJPp3rgT47+O2tEXdj4fsNOt25SKWNVYj38x936Ct4YeclcxniIQdmfQdFeDab8fvEvhTUIbD4j+GGtIpTtW9tUIA99uSrD12nPsa9w03UrPWLCDUNPuY7q0uEEkU0bZV1PcVFSlKHxFU6sZ/CWcUVW1PUrPRrCfUNQuI7W0t0Mks0hwqKO5rw+/+P3ibxbqE1j8N/DD3cMR2te3SEj64yFQem459hUqN029Eur0Q5TUdOp7zRXz/AP8ACcfHfQ83eoeHdP1G2Xl4oo1ZgPYRvu/Q133w0+M+ifEN2sDG+ma1GCXsZmyWx1KNxux3GAR6d6IpSjzQkpLydw59bSVn5noVFFFSWFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFBoooAKKBRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRWR4t8UWHg3w9e65qTEW9qm7aPvSMeFRfckgU0m3ZCbtqy5qur6fodk99ql7b2VrH96WeQIo/E15n4g/aS8D6faXS6ZfTajeJG/kCO3cRvJg7QWIHGcc159ofhnXfjlqB8U+M7qe20UORY2ELbQy5/h9F7FurH0Fa/xH8E+G9K+H+qWvh/Q7SO7jRJFkii3y4V1LfOcsTtB71308JHaWrPPq422xD8GvCiS2c3xA18/a9W1KV5YpZRkxrkgsP8AaY5x6ADFejS63IxxHGqj1bk1yPgDUGu/AOgxeS0KxWqptYYJIJGfxxn8a2Lm4hs4WnuJo4YV+9JIwVR9Sa9GFJbyPFrYiTlaLJdXis/EemzaXrNpHc2c4wwAwVPZl9GHY1y/7PeqXXhrxT4g+Hl3cGeC2LXVmzegIDY9NwZGx65rorS9tr+BZ7S4huIm6SROGU/iK43wMCP2krr0NgxP/fpKyxVOPs2dOX1p+1UWzR+P2qXXijxh4f8AhzaXBgguSt1eMPQk4z67VVmx6keldvo9nY+G9Ng0vRrWO2s4Fwq45Y92PqT3Jrzzxggb9pe0PpYA/wDkJ69GHPFfmHF+OqwqU8NB2jy83zbf+R9nlNCElOrLe9vuLsWpOWAdQc/3etcx4v8Ag1/wkeuaf4o0i9TQdWtpklluQn+tUHO4gY+Yep6jg1veJfEej/DHw82u62S87fLb2yY3yvjhV/qew/XyVLXx58bGF7ruoS6LoMpzb2FsDmVex2/xf7zfgMV2ZNhZ4CmsZjqnLfZddelur8uhljaka8vY0Y3/AK/A9u1D4neCtKmMN54p0iOUcFBcqxB9wCcVb0bxz4X8QyCLSvEGmXkrdIorhS5/4DnNeVRfAPwppFujXOlTz7uN89w2SfopAH5VyGsW/wAKPB+tRXSPcpqemzrILazkd8SIcgHPAwfcV6UM7w9Sq6FOlUcv8P8AwbpephLDVYx55Sil6no37SHjG98LeELGPStRnsb+7vV2vA+1zGgLNz6Z2A/WvS/D+qw65oen6pA4eK7t451Yd9yg/wBa8a8O+DNb+MXiMeLPHFg9losFs9vp2nS8O4cEeYR265zgZIXHAqLQfFetfAJv+EZ8W2F3f+GRK39navbJu8tSSdjD8zjqOcZGMe6oKUFFfF2/T5HFztScnsz3miuf8J+PvDXjiOV9A1WK9MIUyxgMrx5zjKsAR0P5V0FYNNOzN009UFFFFIYUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFeFftL3kup33hLwjG7JHqV55kuD1+ZUX8t7GvTfiJ8QdL+HHh99W1LMsjHy7a2Q4eeT0HoB1J7D8BXiWm6B41+LniHTPGfiKeDSLGzkWaygWL5tgYNhV64OB8zHnsMV14Wm+bneyOXFVEo8vU6nxD49i8OeLdK8C2WjzCCWGNVnRsBFwQoVccqAvJzUPi/xvpvg2C3a9iuZ5blisMMCgsxGM9enUfnUfxf1nWNH0KXVdFkSOS3nQSOYwxER4OM9slc+1YHjLUotStPBPiS2xg6jAwI7CQfMPzGPwr14LljY+enaclJ7bGM3xF8V6r4u0bTrfTDpFtdyqwhnTdJNFn5mbI4GA3QDp1NT+LLmz8U/EldC1m7WDQ9Jt/tE6PJsWR9oPJ/4Eo9cA4603Tte0uf4t63q+r6hbWtvpsX2SBpnAy33Tj16P09a5bxDd2ut+NbrxXHoVxq3h2KZIJiAwWUqgG7jkdAeeOmetNsuMFfRW0/E7f4PWapP4ivNOjli0Oa7AslfOCAWyRn2Kj/8AVW18FYx4m+MHijxLEN1pZw/ZY3HRmJCjH4Rsfxrmrjx7qHi2xHh7wNoVzao6eU91KgjS3j6HGOF+uc+gzXrvwU8L2fg3SJ9JgkSSfCyzydGkc5BbHXHGB9Kwxbaoux0YP+OnLdnC+Lf+Tl7b/sHj/wBFPXq2gWYub4SMMpCNxz69q8o8Xf8AJy9t/wBg8f8Aop69Rlu30vwX4h1GM4lgtJpFI7FYyR+tfnuaYaOIzqhCWygn9zl+p9bhajhhKjX8z/Q8gEjfGf4r31/dAz6BoT/Z7SA8pK27A477iCx9gor22VovD8CwwKjXjrl3xwg9BXl37Nmnww+Fre4YgNcXU0rMe5XCj/0Gu9vZzcXk0hOdznH07VwZ/mEo1alSL1jJwj/dSXvNebb37GuX0E4RT6rmfnfZeiEmuZrlt00ruf8AaPSuX174d+F/EjSyahpMBuJeWuIv3cufXcOp+ua6OjOK+Op4uvTqe1hNqXe7uevKjCUeWUU0ed+G/GN98E9dPh7xBf3GoeGbqCSawuJfmkgZQT5f49MdMlSMZNHg/wANv8Z9VHiPx/qMwtZyX0vRI5/Lj8sHrgHJ49OT1JxxU/xk8K3vinw1bx6ZaNdX1vdKyKpAO1gVbr+B/Cuc8fRjw74h8AXVudjWN0kCgdgrR/0yPxr9LynPHioUIXXtJOSl/wBuq606c2mvkz53E4L2TqSa92NrfN/ofRHh7wjoHhOF4tC0iz09ZMbzBGAz46bj1PU9a16KK9xtvVnOklsFFFFIYUUUUAFFFFABRRRQAUUUGgAooooAKKKKACiiigAooooAKKKKACg0UUAfO/iWNfih8eZNNu/3uj+G4vmiP3XZcFgR7uwB9krJ8afEzxnbeKNS8M2+mxRR3Ev2TTpNpQgngOHPDZHOOMH6Va8Larb+E/iz8SJtUcxrF5t2TjJMYk3cDvkOtYHjbx//AMJJp+lLJod/pavfw3VpeXJAR1VuWB7cEete3Rikl5I8HESbm01cseBZbiXQPFvgzXJWeeySVsu5b5SpBIJ7BgG/4FWF4LXxB4g0vQvDh0q4GnwX6agt+ykIIQSSucYPO7HPfGK77xl8Mj4j1r+2NL1d9Mmni8m6MakiaMjGRgjqvB7HAo1bx34d+GaWPh0w3s5t7dMLCoO1exYkjk4J4rpt3OTnv8Ku3+BnQeA/AOk61eHWNVtL6/lmaUw3twqeVuO7G0EZPPU/lXoOnQ2VvZRw6dHbx2qjCLbgBAPbHFeWfDPwx4c+MHxB8TNqcF0bSSE3UG2QxyIS6jJxkdD05Fdfqn7OeteGC9/4B8T3KSryLO7YKH9tw+U/8CX8aweKpwlyM6HgalSHMmdWBtHHA9BXF+BpHb9pG7G9gP7OKkZ6jy0OPpnmqvhr4i3kernw340sG0fWEIRWddiSntnsCexBKntVnwP/AMnJXeOg09s/9+0p4lp0m0RgoShXSkP8WkH9pi2H/UPH/op69Ys7IazoGsaOxA+127xDP+2hWuO+LXjbwN4T1yG/uILe88SxxGLbbKGnRD0V26KOT1556Vk/D7xr8RPEXiWxlt/Bv2LQpZNtxcXIZSIj1YM23J7jCnNfD18Ji6uaQxUIWhCKTbaV99ur3/A+qp1qUMPKlKV5Sd7L9TF+Al+3/CO3+iTgpdabdsHjPUBv/slYVu/E/Wb/AEfS9P8Asl8+mW91epBd6gke820Rz8wHbnvWT8U9IvPhR8QE8daZbPLourN5eoRIOEkP3vpuxuB/vAjvXeW8thr+lxzp5N5Y3kQYblDJIh9Qf5V8/n+F+p5isbKPNTm7/PqtdL31V9DuwNT22HdBO0o6fLp/kcz8PNfvb6bVtE1HUItTuNMlQxXseMXMDjKMccZ9ay/HviS8PiF9GtvECeH7Owsvtt3eBVaR3Jwkag9c9cDk1kT/AA78PSfE6fSFtprOzm0xbuJLSZo9riTa3Q9MdqseAvBPh+Txd4nE1iLyLTLmKC2N2xlKnYSxOepz69KHSwFOrPGXbXIpcvKt5WV92t76WsvkTz4iUFR82r3fS79fxO08DatqGreDdO1LVk23k0RLkrt38kK2O2Rg/jXEeMYD4n+Kng7w5B87Qzrczgc7V3Bjn/gMZP4iu18Y+KbLwxo82o3JzHENscY4Mr9lH+eBk1R/Z68I3t7cX/xD18A32pkpaIescRPLY7ZwAP8AZHvW3DGE9pip5g48sVflXm+i8kn+ReZVOSjHDXvJ2v6L/NnuFFFFfaHlBRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAVx3xW+IEPw58I3GrbVlvJCILSJujykHBPsACT9Md67GvAfjuD4k+KfgvwtMc2nE8idjukwf/HYyPxrahBTmk9jKtPkg2jzjVPDXirQ7C0+IWs7tT/tRn/tK3kzuEEgwA/oGUnp935fw2tO8OfDe80C7vo9WlnjFq6pDfXQ32ZIzhU4OQenXNd/8QfiToHhW/j0nUxNKzxbmhiiDqFbI+bJA5x0rxvxTD4Aeez1zQpY5YROou9JcvGzoepTuuPQHFe1Da7PBm3KXVG3a/EDXdC8AeGILKOKW+v3kt4pbgZAjR9q8Z75Ayewq98NX1q++O+lt4litjeNayhljVSmzyX28Dij4sW1vbaj4MhtYkigSfbGirgKu6PAArR8GH/jIjTP+vKT/wBEvXJiq0lP2XRxb+4WFmvbwSW93+J0fwqjSL49+PljVUVVYBVGAP3iVvaR8brceLvGGl+Ils9N03QpMQ3QLFpAH2bSOcsTyAo9frWH8Lf+S++P/wDdb/0YlcHpnhKDxp+0XrOmX0fm6fFqFxdXMfaRUPCn2LFR9CawcIyk+bokewpSily92et+LND8J/H/AMIS3Gh3sE19aZFrdhSrwyYz5cgIBCt6H6jpXzfovijxX4f8XTNbJI3iJojpK71zKj8R8erjbjJ+tehaP4v034I/FHxrax2k0mnuALWxgP3pNysignoAHfn0Heuj+H+o+EfH/j6+8Tro11pPiWBMzWc8m5M/cMqjAO7GAc4xnOOc1rSTgmrXiY1WpWl9pG18OvhJpHgu3OveIHhv9bIM9xeXTBo7Y9TtLcZHdzyfauq0f4weBdZ1ePSbLxFbS3kjbIwVdVkb0VyApPpzz2rzD46axqGueINC+HmmTGMai8cl0R/FubCA+wwzEfT0rG+OvgTwz4G0bwzZ+HbMQ6vJOVEisTNOoA+ZvfeVx+IFRKCm1zPVlQm4q8eh9Ja7olj4j0e70jUoRNaXcZjkQ+h7j0I6g9iK+f8A4UXVx4a1zxB4D1CfzG0qdngc8ZTdg49jlW/4Ea+ibQSi0hE5zMI13n/axz+tfOXxfhu/h38WovEunxR3/wDb0BU2Sk+YWUKrYAB6kKQfXIrxcwwTxuEqYaKvJq69V/Vj0aVZUasastEt/Rm1qM8UXxg0d94PmaROhx7Pmq/gGUy3vi6dTgS61KD7gAAVw934q8VXXimx8Qr4J1FWtLeS3EGyQhw3fOzjH0pvh3xp4m8MjUg/gu+k+3Xkl6d6yJs3Y+X7vOMda8Gpw7jnhfZqn73JFbrdSbfXtY7KeaYSNbnc9Lt/gl+Zsaxbnx/8V7bw/cZbS9Ij86dOznALA/UlV+ma6X4u6Jq0+lWWr6Be3NpeaOzTxxQMVDDAyQB/EAvHtkVk/Bazn1m/1zxndPEJb6UwLEh/1eCGbPp/CB9K9NviPJGRn5q8bMMfUwGNo0qT/gpK3S7Xv/fex2YahHFU5zn9tv7un3Gt8KPHifELwda6q2xb2P8AcXka9FlUDJA9CCGH19q7Gvn79n2R9E+JHjHw3GcWmPtEadl2vgf+OyAfhX0DX6G3GVpw2aTXo9TxIXtaW60+4KKKKkoKKKKACiiigAooooAKDRRQAUUUUAFFFFABRRRQAUUUUAFFFFABXgPx7LeGvid4M8WSKfsi4glfsu18n/x2Q/ka9+rlviT4FtfiH4UudFnZYpj+9tpyM+VKPun6ckH2JrWjNQmm9jKtDng0jwf4wazp3hjx7p+txi3vbtoPLubKVNyywHOHDEEA9cfSk0a/+E+v3cN2bKzsbwsCIbhWiUtnjgHYea4CLxfd6LrlnLqEFvfahowbTnLkSR3ECkjaT6ryAw6jHpz3dt4m+FniWSKW+0y2067yDiWExjd/vJ8pH1r3IbHgVYNd/kSfGV/+J74SX/p6b/0OOrfg8Y/aG00/9OUn/ol6qfGEA654RbOc3TYx/vR1a8Jvj9oTTsdrKT/0U9efi1/tC/wv9DLC/wAen6P8zpvhYc/H3x//ALrf+jEqv8KFU/tBePCRkqJ8H0zMlYth43sPhf8AGzxdqHiC0v1ttQYpE8UWeCysG5IyMDtmvYvBXiTwD4m1C71XwzPpj6ndqPtRRBHcuB03qQGIHr0rOreN3bRpHu0rSsr6ps8cttDi139qe8jnQSQ2s/2xlIyMpCpX/wAeK1oKv2f9qPUlh+VZbYlwO5Nuh/mBXdaF8NNU0v4z6x40luLV9NvrYpEgJ81XIjBBGMY+Q857ivP9Vv7TRv2nL671C5itLf7JkyzMFUf6Mvc/Q1cJ80rL+UipHljr3MD4i6pqmkfH22vNMso73UEW3FpbynCyO0W0DqO5PcV6F4F+E2u6n4sTxv8AEW8jvNTjIa1sIyGjtyPu5xx8vZRkZ5JJrza/8J+I/i/qeteO/DzbPs14kWnxMdjzJGOGRjwGGFOD3Y88V1UOv/HrxRa/2EuhR6Szjy5tSeLyWx0J3FiAfdBn0xV1L2STS7kU7J3aO3tvHureIvjZ/wAI7odxG2g6TaudSIQMHmPAG7qCGKjg9mri/wBpX/kcvB3l3Q0qYLKRqbk7YhuX+XX/AIFXqPwu+Gtl8NdCazil+139ywlvLsjBlf0HooycfUnvW34n8IaH4ysBY69p0N9Arb0D5DI3qrDBB+hrlhVjCopJaI6p05TpuL3Z82i41KPg/GKwH/AE/wAao6lNqLFm/wCFr2VxhOoVR+HBqj4w+G178L7+8bWvDn9s6I0n+i6jHKyBQT8oYr0PbBHXoan8CfDKTxZrEGqX+h/2X4fRQ6ws7brrjjBJzg5yTwMdK6cVm1DCU3WraRXW+/ktb3PKpYCrVqeyivwVjtvgA6t4JmxCVb7dLukJz5pwvP4dPwrvdSkUAKWAC/MxPQVAx0nwlpKQxfY9Ns4RiNGYRoo/GvJPHXxMTxC6eGvDM6ySX8i28t67bE+Y7dqk9jnlvTpX5JDB1s6x86tGDUZO93sl5v8AQ+8jWp4HDpVHqlt3Z137PEb67488YeKUU/ZWIt4mx97c+7/0FF/OvoCuY+HPgi1+H3hS10S3YSSrmS5mAx50x+8306AewFdPX6U1FWjDZJJei0PnoXteW71+8KKKKRQUUUUAFFFFABRRRQAUUUGgAooooAKKKKACiiigAooooAKKKKACs7xJdyaf4d1S8iOJLe0mlU+hVCR/KtGob20jv7Oe0mGYp42iceoYYP8AOmtxM+UvhvN4a0f4b3mreIYIJ4ri9ZHEsIlZ2CjCqD36n86qXHhfwvrlpN4g8FKs8tj+9udHvFOHQcnAJyOM9CR9KraXoF3b/wBtfD2d44NZ0y/F9p4m4Sd0GCvP95NrCpNV1zxRJ4jt9Us/B95p+tLDJbXQjiZorkMMA4A7HnOT0HpX0KaaTPm3Fqb11Lfj7xDb+J/+EH1SzUpFPO37vvGweMFfwIq5qY8TeHfiFB4q0HS479orfy1EnK5KspBAIPQ1z+leH5dZ0PS9E06Y2viXR7iW6ks76MxbwzKcoTwcbV4OOprffw18UJ+ZdY0+39lK/wBENcWIw9adWNSlba2phPmhOMqbStff1Nq6+N3igxGLxF8PYLq1PDhFbGPowcVzU7/DbxbOt3ot1deB9eRt0XmZW33/AO8p+T6jb9DVj/hHfiTbfOuvWMpHYkf1SsPXrLxZMjDXPDdlqaAf6+3UCUe4ZDn8wacKVePxRXyf6P8AzNo4qbfvWfo/8z1/4Y/GLVLfWo/Bnj4LHqBwtnqORsugfugsODu7OOD0PPV3jrTPAvj34ov4a1WyvTq9rarI1xC3lo6YDbCQeSA2enfrXzTeX0phSxV7kW8DFo4p/vwE9QD2/DHrium0b4malYeKpfE90Bd6odP+xxuwzucIqK7+pwuT6n601h7S546HoOu5Q5ZH0R4h8eeEPg/o9tpu0K0UeLfTbQAybfU5+6Cf4mPPvXLQfEL4x+N08/wp4St9KsX5jnu1GWHrukKg/gtWvh58NNO8K6XN8QviTOk+pyL9rY3nzLaA9CR/FIeOO3AAzWfe/Hfxr4zvprf4e+HFSyjbb9tvFyT78kIv0+Y1x1atOmnOVrLdt2R1QhJ2Tvd9Fud/8M4PijFf3bePbrTZbMxAQLAE8wSZ/wBgAYxnr3xXodfPD6v8fjyL/Sh7BIP/AImmG/8Aj3dq0UusabbIwwZFEIK/iEJrzJ5lgm7+3h8mdcaVVK3JL7jc/ad8SwNoNh4OtGE+qandRv5KcsqKeMjtuYgD6Guj0iwOlaRY2GdxtreOHPqVUD+lcJoHw7g8IyXnjDxLqMms6xDE9w00hJWPCkkgtyzY4BPTsK4K8s9S8W+DdT+IOra3dW9zFNtsbaJ9saAOBgenUgY54yc187mcqWcONKlUtTg0uazfNOWyS7K2524dzwl5zjeTW19ku56h4w+F+h+LtUXVtSmvvNSNYvKjlAQgE47Ejr2NcJ8WfCuj+G/Blq+l2cVo0F4uHXl2yrZyx5PQflXpnhy/vL7wro89+SbuW0jkmJ6livU/Xr+NeffE6R/GfiLRPAmmHzbme5V7jbz5WRgZ+ilmPtivNyGtjZ4+lhnUbjTb0vokv6/E7sdToRwk6vKry++7PpPw7dyah4f0y8lOZLi0ilb6sgJ/nWhUVpax2VrDawjEcMaxoPQAYH8qlr7xniIKKKKBhRRRQAUUUUAFFFFABRRQaACiiigAooooAKKKKACiiigAooooAKDRRQB5h8Xvg1H49aHW9HuV07xFZgeVPkqs4HIViOQR2YdOnTp49L8WPFXhO7uPDniLRI7jWbYiIFZMFmIBXcFyGyCD8uM5r6wr5V+O/hs2nxmt7qa6lsYNWjhlhu4x/qpVGzP4MqH/AIFXoYKtLm9mefjqEHHnaL/hPwz4gu/EZ8aeMZ4rWaKFlhtxhREuCPm7KACeCSeea63QfFGi+KZbuPS7z7SbRgshCkDnOCCRyODyPSvJNTtdX1zxe3hXxF4wdbKBBK80+2FZBgHAXOC3PGfQmulv/HnhL4d6UdL8MRw311jrG25N396ST+I+w/SvWTseHOnzW6vpbax6RcR2luu+do41P8Uj4H5mmpZWVyokRUdD0ZGyD+INeWaH8Nr/AMfWya/4u1W8Juhvgt48Aqh6HkEKD2AHSoda0HUfg5cW2s6HqE91pUkoiubWb37HHByAcHAINVztGfsYt8qep6F4i8BaH4kt2ju4NsuMJMmN6fQ9fwPFea/Dr4eIvxqs/D9/Il1BYMbxjtwJVVA6Aj6lcj617NZ3Md9aQXcJzFPGsqE91YZH865DwK4b9pC7H/Tg3/opKwxT/dtnTl7bqqL2LH7QGqS+JvGug+Aluvs9iFF7evnAA+Y5P+6isfq1c/N8YbHw5bx2/hrwzLP4fsnFubvJjRj/ALPBGTyfmOTVD486bdat8a1060dkmvYLaAEHoGBBz7Yzmui+LmkWegfCyPTLCIR29vcQIoHU8nLH1J6k18Tm6w08RhsNiFzc+ijdpK+8nbd9F8z6nDOqo1atN2t1/Jf5mb4n+KXiXUVvb/wdbxjRtLCG5vJI1YyM2OAD2Gecc989Ky7q51r4x2l/f/a30vStIst5gTJWe6CFmzz0475wMeprfs9ITSvgFcoqhXubF7qQ+rOQR+m0fhVj4Uaeq/CS52j57xbtifU4KD9FFeN7bDYXDyq4amlKnU5Iytd20u33bs/S+h1clWrUUakm1KPM1+SG/Ct7rxb8Kb7Tbid5JD59lG8hyQpQFRn0Bb8q8v8AC+oWM7QaL4r1d7XR9MleZbNIyyzy7uQxXPHX8Ccda0vAnjfUNM8I3fhbQ9OuLjWL+djBMmNsSsqqWPoRg89BnOeK9N0L4a+H7DQrLTr7TLK/uYVzLcSRgtJIeTz1xngD0FdWKrQyyriFiFZVJXio25lo7yV9t7LrvYnD0Z4uNN0/srW97enmc1f/ABQ1DxZqUPhzwFYtLeXJMaXEoCdBk7FPAAAJy3THSvVvhB8G4/AHnaxq1wuoeIbsEST5LLCp5KqTyST1Y9f5+dfCnT7fXfjtd32l28MWmaJbPGvkoFj3bfLGMcclnP4V9J17mBwtHC0IxoQ5eZJu+ste7/TY5q1Wdao5VJXs2l2+SCiiiugQUUUUAFFFFABRRRQAUUUUAFBoooAKKKKACiiigAooooAKKKKACiiigAooooAK4n4tfDa3+JXho2QdINRtiZbK4boj45Vv9luh/A9q7aiqjJxd0KUVJWZ8cSX0NlcP4d+I2ji31W0QxQXs8RbjHylivLL3DDINc5rmgaXpPhy2mg1Oz1G8mucSvbyAiOPacADr9SR6V9p+JPCOg+LrUWuu6Va38Q+75qfMn+6w5X8DXlfi79mXwtJoeoS+G4Lu31QRF7ZHuS0Zcc7SG9enXjNepDMIyVprU8qWXuLvB6djQsHhaygMGPK8tQoHYYGKbqWmWWsWj2eoW0V1bvjdFIMqcHIrzX4d+L3ubRdGune21WxzA8MnDOF46HuMYI9q7r+17gDHyZ9cV6qjzK6Pn53hLll0NNpINPtVVVWOONQkcajAAAwABXDfDdjJ+0TcSHktYyE/9+0rR1vWYNLs5dR1CfbFGM5J5J7KB6n0p37N+hXuta7rXj6/hMcVxutbTI+9yCxHsAqrn1z6VzY7lhSae7O/K4ylW5uiKnjllH7SdoWAytkjLn18p63PiV4bvfGnhNtO0t4VuPPjlHnMVXAzkZAPrVD9onRbzw/4m0L4h2MLSxWxW1uwvbBJXPswZlz649a3NE1u01rT4dS024EkEoyCOqnurDsR6V+YcUKtQxNDH0vspJPomm3Z/efdZXCnVp1MPLdu/wAmWofDcE3hGHw5fkyQ/Y0tJTEducKASD25FJZaTp/hPw4ul2QZbaCJwvmNuY5ySSfqTVg3k+OGH5V598UPGqadp0mhWLtcazqI8hYovmeNW45A7nOAOvNfLYGjicdWWGi21KV2ul+rfoj1K8aWHg60+it5+hh/BfX9K0jw7qP9o6jZ2g+1ZXzpVVmGxeg6kVb8Q/EK/wDFt0PDPgG1ub28uvke6RSu1TwSufuj1c4AruPB/wCzL4Wh0TT5vEcF3caoYg9yi3JWMOedoC4PHTrzivVvD/hTQvClqbXQ9LtbCI/e8lMF/wDebq34mv0epk+DljJYypeUm7pPb/gnzsMZiFQVCNorv1/4Bz/wm+HFv8NvDK2JdJtRuSJr2dRw744Uf7Kjgfie9drRRXoyk5O7MYxUVZBRRRUjCiiigAooooAKKKKACiiigAoooNABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAeY/Er4E6P46ujrFhcNo+t8E3MS5SYjoXUY5/2gQfrXnEvwm+Munube21LTb2IcLMZlJx/wNc/zr6VorppYurTVos5quEpVHeSPAfD37OWsaxexX3xA1/7VHGciytHJDexcgBR67R+Ne7afp9rpVlBY2NvHbWsCCOKKNdqoo6ACrFFZ1a06jvNmlKjCmrQRX1HTrTVrGewv7eO5tbhDHLFIuVdT1BFeGa3+zxrugX0198PPERs45Dk2V25AHsGAIYem4Z9697orO+ji1dPdPVfcW43aezR85xfDb43ak32W71fTbGE8NMsqg49tiZ/lXffDf4E6N4HvBrN/cvrOuckXMy4SInqUUk/N/tEk/SvTqKmnGFJONKCin2SQ5Jyd5yb9XcKKKKYwooooAKKKKACiiigAooooAKKKKACiiigAoooNABRRRQAUUUUAFFFFABiiiigAooooAKKKKADFFFFABRRRQAUUUUAFFFFABRRRQAUYoooAKKKKADFFFFAAaKKKACiiigAooooAKKKKACiiigAoNFBoAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACijFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFBoAKKKKACiiigAooooAKKM0UAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUGgAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKAP/2Q==';

class LandingScreen extends StatefulWidget {
  const LandingScreen({super.key});
  @override
  State<LandingScreen> createState() => _LandingScreenState();
}

class _LandingScreenState extends State<LandingScreen> {
  // Bottom nav floats away on empty-space tap (Ali, 25 Dec 2026).
  bool _navVisible = true;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final auth = context.watch<AuthProvider>();
    final s = S.of(context);
    final active = provider.selectedPlaylist;
    final loading = provider.isLoading;
    void open(bool categories) => Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => PlayerScreen(openCategories: categories),
      ),
    );
    // Bottom nav on home too, matching the web mobile view
    // (Ali, 24 Dec 2026): same destinations and flows as the
    // player bar — categories/playlists open the player with
    // that tray, quiz/profile push their screens (profile goes
    // to login when signed out, as on the player), and their
    // own nav taps come back through this handler after they
    // pop. Home is the active slot here.
    void onNavTap(int index) {
      switch (index) {
        case 0:
          return;
        case 1:
          open(true);
        case 2:
          Navigator.of(context).pushReplacement(
            MaterialPageRoute(
              builder: (_) => const PlayerScreen(openPlaylists: true),
            ),
          );
        case 3:
          Navigator.of(context).push(
            PageRouteBuilder(
              pageBuilder: (_, _, _) => QuizScreen(onNavigate: onNavTap),
              transitionsBuilder: (_, animation, _, child) => SlideTransition(
                position:
                    Tween<Offset>(
                      begin: const Offset(1, 0),
                      end: Offset.zero,
                    ).animate(
                      CurvedAnimation(parent: animation, curve: Curves.easeOut),
                    ),
                child: child,
              ),
              transitionDuration: const Duration(milliseconds: 300),
            ),
          );
        case 4:
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => auth.isLoggedIn
                  ? ProfileScreen(onNavigate: onNavTap)
                  : const LoginScreen(),
            ),
          );
      }
    }

    return Scaffold(
      bottomNavigationBar: CollapsibleMobileBottomNav(
        visible: _navVisible,
        child: MobileBottomNav(
          activeIndex: 0,
          isLoggedIn: auth.isLoggedIn,
          onTap: onNavTap,
        ),
      ),
      body: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => setState(() => _navVisible = !_navVisible),
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                AppColors.primary,
                AppColors.secondary,
                AppColors.secondary,
              ],
            ),
          ),
          child: SafeArea(
            child: Stack(
              children: [
                if (loading)
                  const Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: LoadingProgressBar(),
                  ),
                // One screen, no scroll (Ali, 26 Dec 2026): the
                // card fills the height, logo/headline shrink
                // on short phones, buttons pinned at the bottom
                // of the card above the bottom nav.
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: .88),
                          borderRadius: BorderRadius.circular(32),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x551173C6),
                              blurRadius: 36,
                              offset: Offset(0, 18),
                            ),
                          ],
                        ),
                        child: Column(
                          children: [
                            Flexible(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(28),
                                child: Image.memory(
                                  base64Decode(_logoBase64),
                                  width: 148,
                                  height: 148,
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            // MEMORIZE ME under the logo, in the
                            // logo's blue/yellow blend (Ali,
                            // 26 Dec 2026). Always LTR: it is
                            // the brand name, not UI text.
                            Directionality(
                              textDirection: TextDirection.ltr,
                              child: ShaderMask(
                                shaderCallback: (bounds) =>
                                    const LinearGradient(
                                      colors: [
                                        Color(0xFF1173C6),
                                        Color(0xFF86D4F8),
                                        Color(0xFFF5C518),
                                      ],
                                    ).createShader(bounds),
                                child: const Text(
                                  'MEMORIZE ME',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 3,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              s.headline,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 32,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFF123A63),
                              ),
                            ),
                            const SizedBox(height: 16),
                            // Active playlist: tapping goes to
                            // the Playlists page (Ali, 26 Dec).
                            InkWell(
                              borderRadius: BorderRadius.circular(999),
                              onTap: () => onNavTap(2),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.secondary.withValues(
                                    alpha: .35,
                                  ),
                                  border: Border.all(
                                    color: AppColors.secondary,
                                  ),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.playlist_play,
                                      size: 20,
                                      color: AppColors.text2,
                                    ),
                                    const SizedBox(width: 8),
                                    Flexible(
                                      child: Text(
                                        loading
                                            ? s.preparingPlaylist
                                            : active != null
                                            ? s.activePlaylist(active.title)
                                            : s.readyToStart,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFF245B7D),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const Spacer(),
                            const SizedBox(height: 20),
                            // دیدن عبارات: second colour (lime
                            // accent); شروع uses the exact Start Quiz model. No
                            // English sub-labels (Ali, 26 Dec).
                            SubmitButton(
                              onPressed: () => open(true),
                              backgroundColor: AppColors.accent,
                              foregroundColor: const Color(0xFF123A63),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(Icons.format_list_bulleted),
                                  const SizedBox(width: 10),
                                  Text(s.viewPhrases),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                            SubmitButton(
                              onPressed: () => open(false),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(Icons.play_arrow),
                                  const SizedBox(width: 10),
                                  Text(s.start),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
